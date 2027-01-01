import AppKit
import Foundation
import ServiceManagement

public final class PasteSettings: ObservableObject {
    public static let shared = PasteSettings()

    private let defaults: UserDefaults

    public var openAtLogin: Bool {
        willSet { objectWillChange.send() }
        didSet {
            do {
                if openAtLogin {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Keep UI aligned with actual system status if registration fails
            }
        }
    }
    public var retention: HistoryRetention {
        willSet { objectWillChange.send() }
        didSet { defaults.set(retention.rawValue, forKey: "retention") }
    }
    @Published public var directPaste: Bool {
        didSet { defaults.set(directPaste, forKey: "directPaste") }
    }
    @Published public var alwaysPlainText: Bool {
        didSet { defaults.set(alwaysPlainText, forKey: "alwaysPlainText") }
    }
    @Published public var soundEffects: Bool {
        didSet { defaults.set(soundEffects, forKey: "soundEffects") }
    }
    @Published public var ignoreConfidential: Bool {
        didSet { defaults.set(ignoreConfidential, forKey: "ignoreConfidential") }
    }
    @Published public var ignoreTransient: Bool {
        didSet { defaults.set(ignoreTransient, forKey: "ignoreTransient") }
    }
    @Published public var ignoredBundleIDs: [String] {
        didSet { defaults.set(ignoredBundleIDs, forKey: "ignoredBundleIDsV2") }
    }
    @Published public var generateLinkPreviews: Bool {
        didSet { defaults.set(generateLinkPreviews, forKey: "generateLinkPreviews") }
    }
    @Published public var enableImageOCR: Bool {
        didSet { defaults.set(enableImageOCR, forKey: "enableImageOCR") }
    }
    @Published public var showInScreenSharing: Bool {
        didSet { defaults.set(showInScreenSharing, forKey: "showInScreenSharing") }
    }
    @Published public var showMenuBarIcon: Bool {
        didSet { defaults.set(showMenuBarIcon, forKey: "showMenuBarIcon") }
    }
    @Published public var runInBackground: Bool {
        didSet { defaults.set(runInBackground, forKey: "runInBackground") }
    }
    @Published public var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") }
    }
    @Published public var activatePasteShortcut: ShortcutBinding? {
        didSet { saveShortcut(activatePasteShortcut, forKey: "activatePasteShortcutV2") }
    }
    @Published public var activatePasteStackShortcut: ShortcutBinding? {
        didSet { saveShortcut(activatePasteStackShortcut, forKey: "activatePasteStackShortcutV2") }
    }
    @Published public var previousPinboardShortcut: ShortcutBinding? {
        didSet { saveShortcut(previousPinboardShortcut, forKey: "previousPinboardShortcutV2") }
    }
    @Published public var nextPinboardShortcut: ShortcutBinding? {
        didSet { saveShortcut(nextPinboardShortcut, forKey: "nextPinboardShortcutV2") }
    }
    public var plainTextModifier: PlainTextModifier {
        willSet { objectWillChange.send() }
        didSet { defaults.set(plainTextModifier.rawValue, forKey: "plainTextModifier") }
    }
    public var quickPasteModifier: QuickPasteModifier {
        willSet { objectWillChange.send() }
        didSet { defaults.set(quickPasteModifier.rawValue, forKey: "quickPasteModifier") }
    }

    private func saveShortcut(_ value: ShortcutBinding?, forKey key: String) {
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        } else {
            defaults.set(Data(), forKey: key) // empty data = explicitly cleared
        }
    }

    private static func loadShortcut(from defaults: UserDefaults, key: String, defaultValue: ShortcutBinding) -> ShortcutBinding? {
        guard let data = defaults.data(forKey: key) else {
            return defaultValue
        }
        if data.isEmpty { return nil }
        return (try? JSONDecoder().decode(ShortcutBinding.self, from: data)) ?? defaultValue
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.openAtLogin = (SMAppService.mainApp.status == .enabled)
        let rawRetention = defaults.string(forKey: "retention") ?? HistoryRetention.month.rawValue
        self.retention = HistoryRetention(rawValue: rawRetention) ?? .month
        self.directPaste = defaults.object(forKey: "directPaste") as? Bool ?? true
        self.alwaysPlainText = defaults.object(forKey: "alwaysPlainText") as? Bool ?? false
        self.soundEffects = defaults.object(forKey: "soundEffects") as? Bool ?? true
        self.ignoreConfidential = defaults.object(forKey: "ignoreConfidential") as? Bool ?? true
        self.ignoreTransient = defaults.object(forKey: "ignoreTransient") as? Bool ?? true
        self.ignoredBundleIDs = defaults.stringArray(forKey: "ignoredBundleIDsV2") ?? [
            "com.apple.Passwords",
            "com.apple.keychainaccess"
        ]
        self.generateLinkPreviews = defaults.object(forKey: "generateLinkPreviews") as? Bool ?? true
        self.enableImageOCR = defaults.object(forKey: "enableImageOCR") as? Bool ?? true
        self.showInScreenSharing = defaults.object(forKey: "showInScreenSharing") as? Bool ?? true
        self.showMenuBarIcon = defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true
        self.runInBackground = defaults.object(forKey: "runInBackground") as? Bool ?? true
        self.hasCompletedOnboarding = defaults.object(forKey: "hasCompletedOnboarding") as? Bool ?? false
        self.activatePasteShortcut = Self.loadShortcut(from: defaults, key: "activatePasteShortcutV2", defaultValue: .defaultActivatePaste)
        self.activatePasteStackShortcut = Self.loadShortcut(from: defaults, key: "activatePasteStackShortcutV2", defaultValue: .defaultActivatePasteStack)
        self.previousPinboardShortcut = Self.loadShortcut(from: defaults, key: "previousPinboardShortcutV2", defaultValue: .defaultPreviousPinboard)
        self.nextPinboardShortcut = Self.loadShortcut(from: defaults, key: "nextPinboardShortcutV2", defaultValue: .defaultNextPinboard)
        let rawPT = defaults.string(forKey: "plainTextModifier") ?? PlainTextModifier.shift.rawValue
        self.plainTextModifier = PlainTextModifier(rawValue: rawPT) ?? .shift
        let rawQP = defaults.string(forKey: "quickPasteModifier") ?? QuickPasteModifier.command.rawValue
        self.quickPasteModifier = QuickPasteModifier(rawValue: rawQP) ?? .command
    }

    public func resetShortcutsToDefault() {
        activatePasteShortcut = .defaultActivatePaste
        activatePasteStackShortcut = .defaultActivatePasteStack
        previousPinboardShortcut = .defaultPreviousPinboard
        nextPinboardShortcut = .defaultNextPinboard
        plainTextModifier = .shift
        quickPasteModifier = .command
    }
}
