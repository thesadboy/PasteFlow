import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// High-performance encrypted SQLite backend (WAL mode) with an in-memory FTS5 trigram search index.
/// - Disk (`pasteflow.sqlite`): stores ONLY indexed structural columns + AES-256-GCM encrypted payloads (zero plaintext on disk).
/// - Memory (`:memory:` FTS5): provides sub-millisecond CJK & Latin substring search across tens of thousands of items.
public final class SQLiteStore {
    private let dbURL: URL
    private let vault: CryptoVault
    private let writeQueue = DispatchQueue(label: "com.nick.pasteflow.sqlite", qos: .userInitiated)

    private var db: OpaquePointer?
    private var ftsDB: OpaquePointer?

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public init(dbURL: URL, vault: CryptoVault) {
        self.dbURL = dbURL
        self.vault = vault
        openDatabases()
    }

    deinit {
        if let db { sqlite3_close_v2(db) }
        if let ftsDB { sqlite3_close_v2(ftsDB) }
    }

    // MARK: - Setup

    private func openDatabases() {
        writeQueue.sync {
            var handle: OpaquePointer?
            if sqlite3_open_v2(dbURL.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK {
                self.db = handle
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dbURL.path)
                exec(handle, "PRAGMA journal_mode = WAL;")
                exec(handle, "PRAGMA synchronous = NORMAL;")
                exec(handle, "PRAGMA foreign_keys = ON;")
                exec(handle, """
                CREATE TABLE IF NOT EXISTS pinboards (
                    id TEXT PRIMARY KEY,
                    sort_order INTEGER NOT NULL,
                    encrypted_payload BLOB NOT NULL
                );
                CREATE TABLE IF NOT EXISTS items (
                    id TEXT PRIMARY KEY,
                    kind TEXT NOT NULL,
                    content_hash TEXT NOT NULL,
                    created_at REAL NOT NULL,
                    last_used_at REAL NOT NULL,
                    is_pinned INTEGER NOT NULL DEFAULT 0,
                    encrypted_payload BLOB NOT NULL
                );
                CREATE TABLE IF NOT EXISTS item_pins (
                    item_id TEXT NOT NULL,
                    pinboard_id TEXT NOT NULL,
                    PRIMARY KEY (item_id, pinboard_id)
                );
                CREATE INDEX IF NOT EXISTS idx_items_last_used ON items(last_used_at DESC);
                CREATE INDEX IF NOT EXISTS idx_items_hash ON items(content_hash);
                CREATE INDEX IF NOT EXISTS idx_items_pinned_used ON items(is_pinned, last_used_at);
                CREATE INDEX IF NOT EXISTS idx_item_pins_board ON item_pins(pinboard_id);
                """)
            }

            var memHandle: OpaquePointer?
            if sqlite3_open(":memory:", &memHandle) == SQLITE_OK {
                self.ftsDB = memHandle
                exec(memHandle, "CREATE VIRTUAL TABLE IF NOT EXISTS items_fts USING fts5(item_id UNINDEXED, content, tokenize='trigram');")
            }
        }
    }

    public func flush() {
        writeQueue.sync {}
    }

    // MARK: - Load All (Cold Start)

    public func loadAllPinboards() -> [Pinboard] {
        writeQueue.sync {
            guard let db else { return [] }
            var result: [Pinboard] = []
            var stmt: OpaquePointer?
            let sql = "SELECT encrypted_payload FROM pinboards ORDER BY sort_order ASC;"
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(stmt) }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let bytes = sqlite3_column_blob(stmt, 0) {
                        let len = Int(sqlite3_column_bytes(stmt, 0))
                        let raw = Data(bytes: bytes, count: len)
                        if let plain = try? vault.decryptIfNeeded(raw).data,
                           let board = try? decoder.decode(Pinboard.self, from: plain) {
                            result.append(board)
                        }
                    }
                }
            }
            return result
        }
    }

    public func totalItemCount() -> Int {
        writeQueue.sync {
            guard let db else { return 0 }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM items;", -1, &stmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(stmt) }
                if sqlite3_step(stmt) == SQLITE_ROW {
                    return Int(sqlite3_column_int64(stmt, 0))
                }
            }
            return 0
        }
    }

    public func loadItems(limit: Int? = nil, offset: Int = 0, indexInFTS: Bool = true) -> [ClipItem] {
        writeQueue.sync {
            guard let db else { return [] }
            var result: [ClipItem] = []
            var stmt: OpaquePointer?
            let sql: String
            if limit != nil {
                sql = "SELECT encrypted_payload FROM items ORDER BY last_used_at DESC LIMIT ? OFFSET ?;"
            } else {
                sql = "SELECT encrypted_payload FROM items ORDER BY last_used_at DESC;"
            }
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(stmt) }
                if let limit {
                    sqlite3_bind_int(stmt, 1, Int32(limit))
                    sqlite3_bind_int(stmt, 2, Int32(offset))
                }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let bytes = sqlite3_column_blob(stmt, 0) {
                        let len = Int(sqlite3_column_bytes(stmt, 0))
                        let raw = Data(bytes: bytes, count: len)
                        if let plain = try? vault.decryptIfNeeded(raw).data,
                           let item = try? decoder.decode(ClipItem.self, from: plain) {
                            result.append(item)
                        }
                    }
                }
            }
            if indexInFTS {
                if offset == 0 {
                    rebuildFTSIndexLocked(items: result)
                } else {
                    for item in result {
                        upsertFTSLocked(item: item)
                    }
                }
            }
            return result
        }
    }

    public func loadAllItems() -> [ClipItem] {
        loadItems(limit: nil, offset: 0, indexInFTS: true)
    }

    // MARK: - Incremental Item Writes (O(1) on background queue)

    public func upsertItem(_ item: ClipItem) {
        let stripped = Self.stripHeavyBlobs(from: item)
        writeQueue.async { [weak self] in
            guard let self else { return }
            self.upsertItemLocked(stripped)
            self.upsertFTSLocked(item: stripped)
        }
    }

    public func upsertItemsBatch(_ items: [ClipItem]) {
        let stripped = items.map(Self.stripHeavyBlobs)
        writeQueue.sync { [weak self] in
            guard let self, let db = self.db else { return }
            self.exec(db, "BEGIN TRANSACTION;")
            for item in stripped {
                self.upsertItemLocked(item)
            }
            self.exec(db, "COMMIT;")
            self.rebuildFTSIndexLocked(items: stripped)
        }
    }

    public func deleteItems(_ itemIDs: [UUID]) {
        guard !itemIDs.isEmpty else { return }
        writeQueue.async { [weak self] in
            guard let self, let db = self.db else { return }
            self.exec(db, "BEGIN TRANSACTION;")
            for id in itemIDs {
                let idStr = id.uuidString
                self.deleteSingleItemLocked(idStr)
                self.deleteFTSLocked(itemID: idStr)
            }
            self.exec(db, "COMMIT;")
        }
    }

    public func deleteUnpinnedItems() {
        writeQueue.async { [weak self] in
            guard let self, let db = self.db else { return }
            var removedIDs: [String] = []
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT id FROM items WHERE is_pinned = 0;", -1, &stmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(stmt) }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let cStr = sqlite3_column_text(stmt, 0) {
                        removedIDs.append(String(cString: cStr))
                    }
                }
            }
            guard !removedIDs.isEmpty else { return }
            self.exec(db, "DELETE FROM items WHERE is_pinned = 0;")
            for idStr in removedIDs {
                self.deleteFTSLocked(itemID: idStr)
            }
        }
    }

    // MARK: - Pinboard Writes

    public func saveAllPinboards(_ pinboards: [Pinboard]) {
        writeQueue.async { [weak self] in
            guard let self, let db = self.db else { return }
            self.exec(db, "BEGIN TRANSACTION;")
            self.exec(db, "DELETE FROM pinboards;")
            let sql = "INSERT INTO pinboards (id, sort_order, encrypted_payload) VALUES (?, ?, ?);"
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(stmt) }
                for (index, board) in pinboards.enumerated() {
                    guard let plain = try? self.encoder.encode(board),
                          let encrypted = try? self.vault.encrypt(plain) else { continue }
                    sqlite3_reset(stmt)
                    sqlite3_bind_text(stmt, 1, board.id.uuidString, -1, SQLITE_TRANSIENT)
                    sqlite3_bind_int(stmt, 2, Int32(index))
                    _ = encrypted.withUnsafeBytes { buf in
                        sqlite3_bind_blob(stmt, 3, buf.baseAddress, Int32(encrypted.count), SQLITE_TRANSIENT)
                    }
                    sqlite3_step(stmt)
                }
            }
            self.exec(db, "COMMIT;")
        }
    }

    // MARK: - In-Memory FTS5 Trigram Search

    /// Returns matching item IDs for queries with 3+ character tokens using FTS5 trigram index.
    /// Returns `nil` when tokens are too short (< 3 chars) so caller falls back to direct in-memory scan.
    public func searchFTS(tokens: [String]) -> Set<UUID>? {
        guard !tokens.isEmpty, tokens.allSatisfy({ $0.count >= 3 }) else { return nil }
        return writeQueue.sync {
            guard let ftsDB else { return nil }
            // Quote each token safely for FTS5 trigram phrase match
            let query = tokens.map { token -> String in
                let escaped = token.replacingOccurrences(of: "\"", with: "\"\"")
                return "\"\(escaped)\""
            }.joined(separator: " AND ")

            var matched = Set<UUID>()
            var stmt: OpaquePointer?
            let sql = "SELECT item_id FROM items_fts WHERE items_fts MATCH ?;"
            if sqlite3_prepare_v2(ftsDB, sql, -1, &stmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_text(stmt, 1, query, -1, SQLITE_TRANSIENT)
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let cStr = sqlite3_column_text(stmt, 0),
                       let uuid = UUID(uuidString: String(cString: cStr)) {
                        matched.insert(uuid)
                    }
                }
                return matched
            }
            return nil
        }
    }

    // MARK: - Internal Helpers

    private static func stripHeavyBlobs(from item: ClipItem) -> ClipItem {
        var copy = item
        copy.rtfData = nil
        copy.htmlData = nil
        copy.rtfdData = nil
        return copy
    }

    private func upsertItemLocked(_ item: ClipItem) {
        guard let db,
              let plain = try? encoder.encode(item),
              let encrypted = try? vault.encrypt(plain) else { return }

        let sql = """
        INSERT INTO items (id, kind, content_hash, created_at, last_used_at, is_pinned, encrypted_payload)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            kind = excluded.kind,
            content_hash = excluded.content_hash,
            last_used_at = excluded.last_used_at,
            is_pinned = excluded.is_pinned,
            encrypted_payload = excluded.encrypted_payload;
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, item.id.uuidString, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, item.kind.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 3, item.contentHash, -1, SQLITE_TRANSIENT)
            sqlite3_bind_double(stmt, 4, item.createdAt.timeIntervalSince1970)
            sqlite3_bind_double(stmt, 5, item.lastUsedAt.timeIntervalSince1970)
            sqlite3_bind_int(stmt, 6, item.pinboardIDs.isEmpty ? 0 : 1)
            _ = encrypted.withUnsafeBytes { buf in
                sqlite3_bind_blob(stmt, 7, buf.baseAddress, Int32(encrypted.count), SQLITE_TRANSIENT)
            }
            sqlite3_step(stmt)
        }

        // Sync item_pins join table
        var delStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM item_pins WHERE item_id = ?;", -1, &delStmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(delStmt) }
            sqlite3_bind_text(delStmt, 1, item.id.uuidString, -1, SQLITE_TRANSIENT)
            sqlite3_step(delStmt)
        }
        if !item.pinboardIDs.isEmpty {
            var insStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT OR IGNORE INTO item_pins (item_id, pinboard_id) VALUES (?, ?);", -1, &insStmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(insStmt) }
                for bid in item.pinboardIDs {
                    sqlite3_reset(insStmt)
                    sqlite3_bind_text(insStmt, 1, item.id.uuidString, -1, SQLITE_TRANSIENT)
                    sqlite3_bind_text(insStmt, 2, bid.uuidString, -1, SQLITE_TRANSIENT)
                    sqlite3_step(insStmt)
                }
            }
        }
    }

    private func deleteSingleItemLocked(_ idStr: String) {
        guard let db else { return }
        for sql in ["DELETE FROM item_pins WHERE item_id = ?;", "DELETE FROM items WHERE id = ?;"] {
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_text(stmt, 1, idStr, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
        }
    }

    private func rebuildFTSIndexLocked(items: [ClipItem]) {
        guard let ftsDB else { return }
        exec(ftsDB, "DELETE FROM items_fts;")
        let sql = "INSERT INTO items_fts (item_id, content) VALUES (?, ?);"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(ftsDB, sql, -1, &stmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(stmt) }
            for item in items {
                sqlite3_reset(stmt)
                sqlite3_bind_text(stmt, 1, item.id.uuidString, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 2, Self.searchableText(for: item), -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
            }
        }
    }

    private func upsertFTSLocked(item: ClipItem) {
        let idStr = item.id.uuidString
        deleteFTSLocked(itemID: idStr)
        guard let ftsDB else { return }
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(ftsDB, "INSERT INTO items_fts (item_id, content) VALUES (?, ?);", -1, &stmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, idStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, Self.searchableText(for: item), -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
    }

    private func deleteFTSLocked(itemID: String) {
        guard let ftsDB else { return }
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(ftsDB, "DELETE FROM items_fts WHERE item_id = ?;", -1, &stmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, itemID, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
    }

    private static func searchableText(for item: ClipItem) -> String {
        [
            item.customTitle ?? "",
            item.title,
            item.textContent ?? "",
            item.urlString ?? "",
            item.linkTitle ?? "",
            item.ocrText ?? "",
            item.colorHex ?? "",
            item.sourceAppName,
            item.kind.displayName,
            (item.filePaths ?? []).joined(separator: " ")
        ].joined(separator: " ").lowercased()
    }

    private func exec(_ handle: OpaquePointer?, _ sql: String) {
        guard let handle else { return }
        sqlite3_exec(handle, sql, nil, nil, nil)
    }
}
