import CryptoKit
import Foundation
import Testing
@testable import PasteFlow

@Test func colorParserHexAndRGB() {
    let hex6 = ColorParser.parse("#ff5733")
    #expect(hex6 != nil)
    #expect(hex6?.hex == "#FF5733")
    #expect(hex6?.rgbString == "rgb(255, 87, 51)")

    let hex3 = ColorParser.parse("#0f0")
    #expect(hex3 != nil)
    #expect(hex3?.hex == "#00FF00")

    let rgb = ColorParser.parse("rgb(16, 32, 48)")
    #expect(rgb != nil)
    #expect(rgb?.hex == "#102030")

    #expect(ColorParser.parse("hello world") == nil)
    #expect(ColorParser.parse("#12345") == nil)
}

@Test func storageDeduplicationPinningAndRetention() {
    let tmpDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("PasteFlowTest-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let storage = StorageService(
        baseDirectory: tmpDir,
        enableSpotlight: false,
        vault: CryptoVault(key: SymmetricKey(size: .bits256))
    )

    let item1 = ClipItem(
        kind: .text,
        title: "First",
        textContent: "First snippet",
        sourceAppName: "Notes",
        lastUsedAt: Date().addingTimeInterval(-10 * 24 * 3600),
        contentHash: StorageService.sha256Hex(Data("First snippet".utf8))
    )
    let item2 = ClipItem(
        kind: .link,
        title: "example.com",
        textContent: "https://example.com",
        urlString: "https://example.com",
        sourceAppName: "Safari",
        lastUsedAt: Date(),
        contentHash: StorageService.sha256Hex(Data("https://example.com".utf8))
    )

    storage.addOrBumpItem(item1)
    storage.addOrBumpItem(item2)
    #expect(storage.items.count == 2)
    #expect(storage.items.first?.id == item2.id)

    // Pin item1 so retention pruning keeps it
    let board = storage.createPinboard(name: "Work", colorHex: "#007AFF")
    storage.togglePin(item1.id, pinboardID: board.id)
    #expect(storage.filteredItems(query: "", kindFilter: nil, pinboardID: board.id).count == 1)

    // Prune with 7-day retention: item1 is 10 days old but pinned, item2 is fresh
    storage.pruneExpiredItems(retention: .week)
    #expect(storage.items.count == 2)

    // Unpin item1 and prune again -> item1 should be removed
    storage.togglePin(item1.id, pinboardID: board.id)
    storage.pruneExpiredItems(retention: .week)
    #expect(storage.items.count == 1)
    #expect(storage.items.first?.id == item2.id)
}

@Test func webURLDetectionAndOCRSearch() {
    #expect(StorageService.isWebURL("https://github.com/storytold/craft-anything"))
    #expect(!StorageService.isWebURL("not a url"))
    #expect(!StorageService.isWebURL("https://example.com\nsecond line"))
    #expect(ShortcutBinding.defaultActivatePaste.displayString == "⇧⌘V")
    #expect(ShortcutBinding.defaultActivatePasteStack.displayString == "⇧⌘C")
    #expect(ShortcutBinding.defaultNextPinboard.displayString == "⌘→")
    #expect(ShortcutBinding.defaultPreviousPinboard.displayString == "⌘←")

    let tmpDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("PasteFlowOCRTest-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }
    let storage = StorageService(
        baseDirectory: tmpDir,
        enableSpotlight: false,
        vault: CryptoVault(key: SymmetricKey(size: .bits256))
    )
    let imgItem = ClipItem(
        kind: .image,
        title: "图片 100×100",
        ocrText: "发票号码 123456",
        sourceAppName: "Preview",
        contentHash: "abc"
    )
    storage.addOrBumpItem(imgItem)
    #expect(storage.filteredItems(query: "发票号码", kindFilter: .image, pinboardID: nil).count == 1)
}

@Test func encryptedStorageAtRestAndLegacyMigration() throws {
    let tmpDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("PasteFlowVaultTest-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let testKey = SymmetricKey(size: .bits256)
    let vault = CryptoVault(key: testKey)

    let storage1 = StorageService(baseDirectory: tmpDir, enableSpotlight: false, vault: vault)
    let secretText = "SUPER_SECRET_CLIPBOARD_TOKEN_987654"
    let rtfBytes = Data("{\\rtf1\\ansi Secret Rich Text}".utf8)
    let item = ClipItem(
        kind: .text,
        title: secretText,
        textContent: secretText,
        rtfData: rtfBytes,
        sourceAppName: "Notes",
        contentHash: StorageService.sha256Hex(Data(secretText.utf8))
    )
    storage1.addOrBumpItem(item)
    storage1.flush()

    // Verify SQLite DB exists and contains ZERO plaintext of secretText
    let rawDB = try Data(contentsOf: tmpDir.appendingPathComponent("pasteflow.sqlite"))
    #expect(rawDB.range(of: Data(secretText.utf8)) == nil)

    // Verify rich text blob was externalized & encrypted
    let rawBlob = try Data(contentsOf: tmpDir.appendingPathComponent("blobs/\(item.id.uuidString).rtf"))
    #expect(vault.isEncrypted(rawBlob))
    #expect(rawBlob.range(of: Data("Secret Rich Text".utf8)) == nil)

    // Verify reload with same key decrypts identically & FTS5 trigram search works
    let storage2 = StorageService(baseDirectory: tmpDir, enableSpotlight: false, vault: vault)
    #expect(storage2.items.count == 1)
    #expect(storage2.items.first?.textContent == secretText)
    #expect(storage2.loadRTF(for: storage2.items[0]) == rtfBytes)
    #expect(storage2.filteredItems(query: "CLIPBOARD_TOKEN", kindFilter: nil, pinboardID: nil).count == 1)
}

@Test func largeHistoryProgressiveLoadAndFTSSearch() throws {
    let tmpDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("PasteFlowLargeTest-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let vault = CryptoVault(key: SymmetricKey(size: .bits256))
    let storage1 = StorageService(baseDirectory: tmpDir, enableSpotlight: false, vault: vault)

    // Insert 230 items (> 200 progressive threshold)
    for i in 0..<230 {
        let text = i == 5 ? "NEEDLE_OLD_ITEM_中文关键词" : "History entry number \(i)"
        let item = ClipItem(
            kind: .text,
            title: text,
            textContent: text,
            sourceAppName: "Notes",
            lastUsedAt: Date().addingTimeInterval(Double(i)),
            contentHash: StorageService.sha256Hex(Data(text.utf8))
        )
        storage1.addOrBumpItem(item)
    }
    storage1.flush()
    #expect(storage1.items.count == 230)

    // Cold-start reload: initial sync batch should load 200 items immediately
    let storage2 = StorageService(baseDirectory: tmpDir, enableSpotlight: false, vault: vault)
    #expect(storage2.items.count == 200)

    // Wait briefly for background progressive batch to merge remaining 30 items
    let deadline = Date().addingTimeInterval(2.0)
    while storage2.items.count < 230 && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
    #expect(storage2.items.count == 230)
    #expect(Set(storage2.items.map(\.id)).count == 230)
    #expect(storage2.filteredItems(query: "中文关键词", kindFilter: nil, pinboardID: nil).count == 1)
}

@Test func updateMirrorProxyURLAndVersionComparison() {
    let target = "https://api.github.com/repos/thesadboy/PasteFlow/releases/latest"

    #expect(
        UpdateManager.proxiedURL(for: target)?.absoluteString
            == "https://gh-proxy.com/https://api.github.com/repos/thesadboy/PasteFlow/releases/latest"
    )
    #expect(
        UpdateManager.proxiedURL(for: target, prefix: "gh-proxy.com")?.absoluteString
            == "https://gh-proxy.com/https://api.github.com/repos/thesadboy/PasteFlow/releases/latest"
    )
    #expect(
        UpdateManager.proxiedURL(for: target, prefix: "   ")?.absoluteString == target
    )

    #expect(UpdateManager.compareVersions(latest: "2.0.1", current: "2.0.0"))
    #expect(!UpdateManager.compareVersions(latest: "2.0.0", current: "2.0.0"))
    #expect(!UpdateManager.compareVersions(latest: "1.9.9", current: "2.0.0"))
}
