import AppKit
import ServiceManagement
import SwiftUI

final class ClosableSettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command && event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        performClose(nil)
    }
}

public final class SettingsWindowController {
    private var window: NSWindow?
    private let settings: PasteSettings
    private let storage: StorageService
    private let localState = SettingsLocalState()
    private let onOpenOnboarding: () -> Void

    public init(
        settings: PasteSettings = .shared,
        storage: StorageService,
        onOpenOnboarding: @escaping () -> Void = {}
    ) {
        self.settings = settings
        self.storage = storage
        self.onOpenOnboarding = onOpenOnboarding
    }

    public func show(tab: SettingsTab? = nil) {
        if let tab {
            localState.selectedTab = tab
        }
        if window == nil {
            let w = ClosableSettingsWindow(
                contentRect: NSRect(x: 0, y: 0, width: 680, height: 610),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            w.title = "设置"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.center()
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(
                rootView: SettingsView(
                    settings: settings,
                    storage: storage,
                    local: localState,
                    onOpenOnboarding: onOpenOnboarding
                )
            )
            self.window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

public enum SettingsTab: Int, CaseIterable, Identifiable {
    case general, privacy, shortcuts, about
    public var id: Int { rawValue }
    var title: String {
        switch self {
        case .general: return "通用"
        case .privacy: return "隐私"
        case .shortcuts: return "键盘快捷键"
        case .about: return "关于"
        }
    }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .privacy: return "hand.raised"
        case .shortcuts: return "keyboard"
        case .about: return "info.circle"
        }
    }
}

final class SettingsLocalState: ObservableObject {
    @Published var selectedTab: SettingsTab = .general
    @Published var isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
    @Published var selectedIgnoredBundleID: String? = nil
    @Published var isDraggingRetention: Bool = false
    @Published var retentionSliderValue: Double = PasteSettings.shared.retention.sliderPosition
    @Published var autoCheckUpdates: Bool = UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoCheckUpdates, forKey: "autoCheckUpdates") }
    }
    @Published var showEraseConfirm: Bool = false
    @Published var showResetShortcutsConfirm: Bool = false
}

struct SettingsView: View {
    @ObservedObject var settings: PasteSettings
    @ObservedObject var storage: StorageService
    @ObservedObject var local: SettingsLocalState
    @ObservedObject var updater: UpdateManager = .shared
    let onOpenOnboarding: () -> Void

    var retentionSliderBinding: Binding<Double> {
        let settingsRef = settings
        let localRef = local
        return Binding<Double>(
            get: { localRef.isDraggingRetention ? localRef.retentionSliderValue : settingsRef.retention.sliderPosition },
            set: { newVal in
                localRef.retentionSliderValue = newVal
                settingsRef.retention = HistoryRetention.fromSliderPosition(newVal)
            }
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar (1:1 Paste macOS System Settings Style)
            ZStack {
                VisualEffectBackground(material: .sidebar, blendingMode: .behindWindow)
                VStack(alignment: .leading, spacing: 4) {
                    Spacer().frame(height: 46)

                    ForEach(SettingsTab.allCases) { tab in
                        let isSelected = (local.selectedTab == tab)
                        Button {
                            local.selectedTab = tab
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundColor(isSelected ? .white : .accentColor)
                                    .frame(width: 20, alignment: .center)
                                Text(tab.title)
                                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                                    .foregroundColor(isSelected ? .white : .primary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32, alignment: .leading)
                            .background(
                                isSelected
                                    ? Color.accentColor
                                    : Color.clear
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Button {
                        onOpenOnboarding()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "questionmark.circle")
                                .font(.system(size: 14))
                            Text("帮助中心")
                                .font(.system(size: 13))
                        }
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 8)
                }
                .padding(.horizontal, 12)
            }
            .frame(width: 200)

            Divider()

            // Right Detail Area
            VStack(alignment: .leading, spacing: 0) {
                Text(local.selectedTab.title)
                    .font(.system(size: 16, weight: .semibold))
                    .padding(.horizontal, 26)
                    .padding(.top, 20)
                    .padding(.bottom, 16)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch local.selectedTab {
                        case .general:
                            generalContent
                        case .privacy:
                            privacyContent
                        case .shortcuts:
                            shortcutsContent
                        case .about:
                            aboutContent
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onAppear {
            local.isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
            local.retentionSliderValue = settings.retention.sliderPosition
        }
        .alert("您确定要删除剪贴板历史记录吗？", isPresented: $local.showEraseConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除历史", role: .destructive) {
                storage.clearUnpinnedHistory()
            }
        } message: {
            Text("已固定的项目和 Pinboards 不会被删除。此操作无法撤销。")
        }
        .alert("您确定要将所有快捷方式重置为默认值吗？", isPresented: $local.showResetShortcutsConfirm) {
            Button("取消", role: .cancel) {}
            Button("重置", role: .destructive) {
                settings.resetShortcutsToDefault()
            }
        }
    }

}
