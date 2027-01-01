import AppKit
import CryptoKit
import Foundation

public final class StorageService: ObservableObject {
    @Published public private(set) var items: [ClipItem] = []
    @Published public private(set) var pinboards: [Pinboard] = []

    public let baseDirectory: URL
    public let databaseURL: URL
    private let imagesDirectory: URL
    private let blobsDirectory: URL
    private let enableSpotlight: Bool
    private let vault: CryptoVault
    private let store: SQLiteStore
    private let blobCache = NSCache<NSString, NSData>()

    public init(baseDirectory: URL? = nil, enableSpotlight: Bool = false, vault: CryptoVault = .shared) {
        self.vault = vault
        let dir: URL
        if let baseDirectory {
            dir = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            dir = appSupport.appendingPathComponent("PasteFlow", isDirectory: true)
        }
        self.baseDirectory = dir
        self.databaseURL = dir.appendingPathComponent("pasteflow.sqlite")
        self.imagesDirectory = dir.appendingPathComponent("images", isDirectory: true)
        self.blobsDirectory = dir.appendingPathComponent("blobs", isDirectory: true)
        self.enableSpotlight = enableSpotlight

        self.blobCache.countLimit = 64
        self.blobCache.totalCostLimit = 16 * 1024 * 1024

        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.createDirectory(at: blobsDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: imagesDirectory.path)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: blobsDirectory.path)

        self.store = SQLiteStore(dbURL: databaseURL, vault: vault)

        if !enableSpotlight {
            SpotlightIndexer.removeAll()
        }

        load()
    }

    public func flush() {
        store.flush()
    }

    public func load() {
        var loadedPinboards = store.loadAllPinboards()
        let initialBatchLimit = 200
        let totalCount = store.totalItemCount()
        let loadedItems = totalCount > initialBatchLimit
            ? store.loadItems(limit: initialBatchLimit, offset: 0, indexInFTS: true)
            : store.loadAllItems()

        if loadedPinboards.isEmpty {
            loadedPinboards = [Pinboard(name: "实用链接", colorHex: "#FF3B30")]
            store.saveAllPinboards(loadedPinboards)
        }

        self.pinboards = loadedPinboards
        self.items = loadedItems

        // If database has > 200 items, progressively load the remainder + FTS5 in background,
        // then run retention pruning so older unpinned items beyond 200 are also cleaned up.
        if totalCount > initialBatchLimit {
            let storeRef = store
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let remaining = storeRef.loadItems(limit: totalCount - initialBatchLimit, offset: initialBatchLimit, indexInFTS: true)
                guard !remaining.isEmpty else { return }
                DispatchQueue.main.async {
                    guard let self else { return }
                    let existingIDs = Set(self.items.map(\.id))
                    let uniqueNew = remaining.filter { !existingIDs.contains($0.id) }
                    if !uniqueNew.isEmpty {
                        self.items.append(contentsOf: uniqueNew)
                    }
                    self.pruneExpiredItems(retention: PasteSettings.shared.retention)
                }
            }
        }
    }

    // MARK: - Encrypted Rich-Text Blob Storage (On-Demand)

    private func blobURL(for itemID: UUID, ext: String) -> URL {
        blobsDirectory.appendingPathComponent("\(itemID.uuidString).\(ext)")
    }

    private func saveRichTextBlobs(for item: ClipItem) {
        if let rtf = item.rtfData {
            writeBlob(rtf, itemID: item.id, ext: "rtf")
        }
        if let html = item.htmlData {
            writeBlob(html, itemID: item.id, ext: "html")
        }
        if let rtfd = item.rtfdData {
            writeBlob(rtfd, itemID: item.id, ext: "rtfd")
        }
    }

    private func writeBlob(_ data: Data, itemID: UUID, ext: String) {
        let key = "\(itemID.uuidString).\(ext)" as NSString
        blobCache.setObject(data as NSData, forKey: key, cost: data.count)
        let url = blobURL(for: itemID, ext: ext)
        try? vault.writeEncrypted(data, to: url)
    }

    private func removeBlob(itemID: UUID, ext: String) {
        let key = "\(itemID.uuidString).\(ext)" as NSString
        blobCache.removeObject(forKey: key)
        try? FileManager.default.removeItem(at: blobURL(for: itemID, ext: ext))
    }

    private func loadBlob(itemID: UUID, ext: String) -> Data? {
        let key = "\(itemID.uuidString).\(ext)" as NSString
        if let cached = blobCache.object(forKey: key) {
            return cached as Data
        }
        let url = blobURL(for: itemID, ext: ext)
        guard FileManager.default.fileExists(atPath: url.path),
              let data = vault.readDecrypted(from: url) else {
            return nil
        }
        blobCache.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }

    public func loadRTF(for item: ClipItem) -> Data? {
        item.rtfData ?? loadBlob(itemID: item.id, ext: "rtf")
    }

    public func loadHTML(for item: ClipItem) -> Data? {
        item.htmlData ?? loadBlob(itemID: item.id, ext: "html")
    }

    public func loadRTFD(for item: ClipItem) -> Data? {
        item.rtfdData ?? loadBlob(itemID: item.id, ext: "rtfd")
    }

    private func stripRichText(from item: ClipItem) -> ClipItem {
        var copy = item
        copy.rtfData = nil
        copy.htmlData = nil
        copy.rtfdData = nil
        return copy
    }

    public func saveImageData(_ pngData: Data) -> String? {
        let fileName = "\(UUID().uuidString).png"
        let url = imagesDirectory.appendingPathComponent(fileName)
        do {
            try vault.writeEncrypted(pngData, to: url)
            return fileName
        } catch {
            return nil
        }
    }

    public func imageURL(for fileName: String) -> URL {
        imagesDirectory.appendingPathComponent(fileName)
    }

    public func loadImageData(for fileName: String) -> Data? {
        vault.readDecrypted(from: imageURL(for: fileName))
    }

    public func loadImage(for item: ClipItem) -> NSImage? {
        guard let fileName = item.imageFileName,
              let data = loadImageData(for: fileName) else { return nil }
        return NSImage(data: data)
    }

    public func addOrBumpItem(_ newItem: ClipItem) {
        let savedItem: ClipItem
        if let existingIndex = items.firstIndex(where: { $0.contentHash == newItem.contentHash }) {
            var existing = items.remove(at: existingIndex)
            existing.lastUsedAt = Date()
            existing.sourceAppName = newItem.sourceAppName
            existing.sourceAppBundleID = newItem.sourceAppBundleID
            items.insert(existing, at: 0)
            savedItem = existing
            if let imageFile = newItem.imageFileName, imageFile != existing.imageFileName {
                try? FileManager.default.removeItem(at: imageURL(for: imageFile))
            }
        } else {
            saveRichTextBlobs(for: newItem)
            let compact = stripRichText(from: newItem)
            items.insert(compact, at: 0)
            savedItem = compact
        }
        store.upsertItem(savedItem)
        if enableSpotlight {
            SpotlightIndexer.index(item: savedItem)
        }
    }

    public func bumpItemToTop(_ itemID: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        var item = items.remove(at: idx)
        item.lastUsedAt = Date()
        items.insert(item, at: 0)
        store.upsertItem(item)
    }

    public func updateTextItem(_ itemID: UUID, newText: String, rtfData: Data? = nil) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        var item = items[idx]
        item.textContent = newText
        item.title = String(newText.prefix(80))
        if let rtfData {
            writeBlob(rtfData, itemID: item.id, ext: "rtf")
        } else {
            removeBlob(itemID: item.id, ext: "rtf")
            removeBlob(itemID: item.id, ext: "html")
            removeBlob(itemID: item.id, ext: "rtfd")
        }
        if rtfData == nil, let parsed = ColorParser.parse(newText) {
            item.kind = .color
            item.colorHex = parsed.hex
        } else if rtfData == nil, Self.isWebURL(newText) {
            item.kind = .link
            item.urlString = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            item.kind = .text
            item.colorHex = nil
            item.urlString = nil
        }
        item.contentHash = Self.sha256Hex(Data(newText.utf8))
        items[idx] = item
        store.upsertItem(item)
        if enableSpotlight {
            SpotlightIndexer.index(item: item)
        }
    }

    public func renameItem(_ itemID: UUID, customTitle: String?) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        let trimmed = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        items[idx].customTitle = (trimmed?.isEmpty == false) ? trimmed : nil
        store.upsertItem(items[idx])
        if enableSpotlight {
            SpotlightIndexer.index(item: items[idx])
        }
    }

    public func duplicateItem(_ itemID: UUID) {
        guard let original = items.first(where: { $0.id == itemID }) else { return }
        var newImageName: String? = nil
        if let origImage = original.imageFileName,
           let data = loadImageData(for: origImage) {
            newImageName = saveImageData(data)
        }
        let copy = ClipItem(
            kind: original.kind,
            title: original.title,
            customTitle: original.customTitle,
            textContent: original.textContent,
            rtfData: loadRTF(for: original),
            htmlData: loadHTML(for: original),
            rtfdData: loadRTFD(for: original),
            urlString: original.urlString,
            imageFileName: newImageName,
            imageWidth: original.imageWidth,
            imageHeight: original.imageHeight,
            ocrText: original.ocrText,
            linkTitle: original.linkTitle,
            filePaths: original.filePaths,
            colorHex: original.colorHex,
            sourceAppName: original.sourceAppName,
            sourceAppBundleID: original.sourceAppBundleID,
            pinboardIDs: original.pinboardIDs,
            contentHash: original.contentHash + "-dup-\(UUID().uuidString.prefix(6))"
        )
        saveRichTextBlobs(for: copy)
        let compact = stripRichText(from: copy)
        items.insert(compact, at: 0)
        store.upsertItem(compact)
    }

    public func deleteItems(_ itemIDs: Set<UUID>) {
        guard !itemIDs.isEmpty else { return }
        let removed = items.filter { itemIDs.contains($0.id) }
        for item in removed {
            removeAssociatedFiles(for: item)
        }
        let removedIDs = removed.map(\.id)
        if enableSpotlight {
            SpotlightIndexer.remove(itemIDs: removedIDs)
        }
        items.removeAll { itemIDs.contains($0.id) }
        store.deleteItems(removedIDs)
    }

    public func pinItems(_ itemIDs: Set<UUID>, pinboardID: UUID) {
        for idx in items.indices where itemIDs.contains(items[idx].id) {
            if !items[idx].pinboardIDs.contains(pinboardID) {
                items[idx].pinboardIDs.append(pinboardID)
                store.upsertItem(items[idx])
            }
        }
    }

    public func updateOCRText(_ itemID: UUID, ocrText: String) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[idx].ocrText = ocrText
        store.upsertItem(items[idx])
        if enableSpotlight {
            SpotlightIndexer.index(item: items[idx])
        }
    }

    public func updateLinkMetadata(
        _ itemID: UUID,
        title: String?,
        iconFileName: String?,
        previewImageFileName: String?
    ) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        if let title, !title.isEmpty {
            items[idx].linkTitle = title
            items[idx].title = title
        }
        if let iconFileName {
            items[idx].linkIconFileName = iconFileName
        }
        if let previewImageFileName {
            items[idx].linkPreviewImageFileName = previewImageFileName
        }
        store.upsertItem(items[idx])
        if enableSpotlight {
            SpotlightIndexer.index(item: items[idx])
        }
    }

    public func rotateImage(_ itemID: UUID, clockwise: Bool) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }),
              let image = loadImage(for: items[idx]),
              let rotated = Self.rotateNSImage(image, clockwise: clockwise),
              let tiff = rotated.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            return
        }
        if let oldFile = items[idx].imageFileName {
            AsyncImageCache.shared.invalidate(fileName: oldFile)
            try? FileManager.default.removeItem(at: imageURL(for: oldFile))
        }
        if let newFile = saveImageData(pngData) {
            items[idx].imageFileName = newFile
            items[idx].imageWidth = rep.pixelsWide
            items[idx].imageHeight = rep.pixelsHigh
            items[idx].title = "图片 \(rep.pixelsWide)×\(rep.pixelsHigh)"
            items[idx].contentHash = Self.sha256Hex(pngData)
            store.upsertItem(items[idx])
        }
    }

    private static func rotateNSImage(_ image: NSImage, clockwise: Bool) -> NSImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let newSize = NSSize(width: size.height, height: size.width)
        let rotated = NSImage(size: newSize)
        rotated.lockFocus()
        let transform = NSAffineTransform()
        transform.translateX(by: newSize.width / 2, yBy: newSize.height / 2)
        transform.rotate(byDegrees: clockwise ? -90 : 90)
        transform.translateX(by: -size.width / 2, yBy: -size.height / 2)
        transform.concat()
        image.draw(at: .zero, from: NSRect(origin: .zero, size: size), operation: .copy, fraction: 1.0)
        rotated.unlockFocus()
        return rotated
    }

    public func deleteItem(_ itemID: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        let removed = items.remove(at: idx)
        removeAssociatedFiles(for: removed)
        if enableSpotlight {
            SpotlightIndexer.remove(itemID: removed.id)
        }
        store.deleteItems([removed.id])
    }

    public func clearUnpinnedHistory() {
        let removed = items.filter { $0.pinboardIDs.isEmpty }
        for item in removed {
            removeAssociatedFiles(for: item)
        }
        if enableSpotlight {
            SpotlightIndexer.remove(itemIDs: removed.map(\.id))
        }
        items.removeAll { $0.pinboardIDs.isEmpty }
        store.deleteUnpinnedItems()
    }

    public func pruneExpiredItems(retention: HistoryRetention, now: Date = Date()) {
        guard let maxAge = retention.timeInterval else { return }
        let cutoff = now.addingTimeInterval(-maxAge)
        let expired = items.filter { $0.pinboardIDs.isEmpty && $0.lastUsedAt < cutoff }
        guard !expired.isEmpty else { return }
        for item in expired {
            removeAssociatedFiles(for: item)
        }
        let expiredIDs = expired.map(\.id)
        if enableSpotlight {
            SpotlightIndexer.remove(itemIDs: expiredIDs)
        }
        items.removeAll { $0.pinboardIDs.isEmpty && $0.lastUsedAt < cutoff }
        store.deleteItems(expiredIDs)
    }

    private func removeAssociatedFiles(for item: ClipItem) {
        for name in [item.imageFileName, item.linkIconFileName, item.linkPreviewImageFileName].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: imageURL(for: name))
        }
        removeBlob(itemID: item.id, ext: "rtf")
        removeBlob(itemID: item.id, ext: "html")
        removeBlob(itemID: item.id, ext: "rtfd")
    }

    public func togglePin(_ itemID: UUID, pinboardID: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        if let pIdx = items[idx].pinboardIDs.firstIndex(of: pinboardID) {
            items[idx].pinboardIDs.remove(at: pIdx)
        } else {
            items[idx].pinboardIDs.append(pinboardID)
        }
        store.upsertItem(items[idx])
    }

    @discardableResult
    public func createPinboard(name: String, colorHex: String) -> Pinboard {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let board = Pinboard(name: trimmed.isEmpty ? "Untitled" : trimmed, colorHex: colorHex)
        pinboards.append(board)
        store.saveAllPinboards(pinboards)
        return board
    }

    public func renamePinboard(_ id: UUID, newName: String, colorHex: String? = nil) {
        guard let idx = pinboards.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            pinboards[idx].name = trimmed
        }
        if let colorHex {
            pinboards[idx].colorHex = colorHex
        }
        store.saveAllPinboards(pinboards)
    }

    public func reorderPinboard(draggedID: UUID, targetID: UUID) {
        guard draggedID != targetID,
              let fromIdx = pinboards.firstIndex(where: { $0.id == draggedID }),
              let toIdx = pinboards.firstIndex(where: { $0.id == targetID }) else {
            return
        }
        let moved = pinboards.remove(at: fromIdx)
        pinboards.insert(moved, at: toIdx)
        store.saveAllPinboards(pinboards)
    }

    public func deletePinboard(_ id: UUID) {
        pinboards.removeAll { $0.id == id }
        for idx in items.indices {
            if items[idx].pinboardIDs.contains(id) {
                items[idx].pinboardIDs.removeAll { $0 == id }
                store.upsertItem(items[idx])
            }
        }
        store.saveAllPinboards(pinboards)
    }

    public func uniqueSourceApps() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in items {
            if !item.sourceAppName.isEmpty && !seen.contains(item.sourceAppName) {
                seen.insert(item.sourceAppName)
                result.append(item.sourceAppName)
            }
        }
        return result
    }

    public func filteredItems(
        from sourceItems: [ClipItem]? = nil,
        query: String,
        kindFilter: ClipItemKind?,
        pinboardID: UUID?,
        appFilter: String? = nil,
        dateFilter: DateFilter = .all
    ) -> [ClipItem] {
        let baseItems = sourceItems ?? items
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let tokens = q.isEmpty ? [] : q.split(separator: " ").map(String.init)
        let ftsMatches: Set<UUID>? = tokens.isEmpty ? nil : store.searchFTS(tokens: tokens)

        return baseItems.filter { item in
            if let pinboardID, !item.pinboardIDs.contains(pinboardID) {
                return false
            }
            if let kindFilter, item.kind != kindFilter {
                return false
            }
            if let appFilter, !appFilter.isEmpty, item.sourceAppName != appFilter {
                return false
            }
            if !dateFilter.matches(item.lastUsedAt) {
                return false
            }
            if !tokens.isEmpty {
                if let ftsMatches {
                    return ftsMatches.contains(item.id)
                }
                let haystack = [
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
                for token in tokens {
                    if !haystack.contains(token) {
                        return false
                    }
                }
            }
            return true
        }
    }

    public static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func isWebURL(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains("\n"), !trimmed.contains(" "),
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              url.host != nil else {
            return false
        }
        return true
    }
}
