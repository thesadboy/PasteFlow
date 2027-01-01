import AppKit
import Carbon
import Combine
import Foundation

public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var storage: StorageService!
    private var pasteStack: PasteStackModel!
    private var monitor: ClipboardMonitor!
    private var hotKeyManager: HotKeyManager!
    private var shelfController: ShelfPanelController!
    private var stackController: PasteStackPanelController!
    private var settingsController: SettingsWindowController!
    private var onboardingController: OnboardingWindowController!
    private var cancellables: Set<AnyCancellable> = []

    private var pauseMenuItem: NSMenuItem!

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(PasteSettings.shared.runInBackground ? .accessory : .regular)

        storage = StorageService()
        pasteStack = PasteStackModel()
        monitor = ClipboardMonitor(storage: storage, settings: .shared, pasteStack: pasteStack)
        settingsController = SettingsWindowController(
            settings: .shared,
            storage: storage,
            onOpenOnboarding: { [weak self] in
                self?.onboardingController.show()
            }
        )
        onboardingController = OnboardingWindowController(settings: .shared)
        shelfController = ShelfPanelController(
            storage: storage,
            monitor: monitor,
            settings: .shared,
            onOpenSettings: { [weak self] in
                self?.settingsController.show(tab: .general)
            },
            onOpenAbout: { [weak self] in
                self?.settingsController.show(tab: .about)
            },
            onOpenHelp: { [weak self] in
                self?.onboardingController.show()
            }
        )
        stackController = PasteStackPanelController(
            stackModel: pasteStack,
            monitor: monitor,
            onClose: {}
        )

        setupMainMenu()
        setupMenuBar()
        setupHotKeys()
        observeSettingsChanges()
        monitor.start()

        if !PasteSettings.shared.hasCompletedOnboarding {
            onboardingController.show()
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "退出 PasteFlow", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(NSMenuItem(title: "撤销", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(NSMenuItem(title: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "clipboard.on.clipboard", accessibilityDescription: "PasteFlow")
            button.toolTip = "PasteFlow (⇧⌘V)"
        }

        let menu = NSMenu()
        let showItem = NSMenuItem(title: "显示 PasteFlow", action: #selector(toggleShelf), keyEquivalent: "V")
        showItem.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(showItem)

        let stackItem = NSMenuItem(title: "Paste Stack", action: #selector(toggleStack), keyEquivalent: "C")
        stackItem.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(stackItem)

        menu.addItem(.separator())

        pauseMenuItem = NSMenuItem(title: "暂停捕获", action: nil, keyEquivalent: "")
        let pauseSubmenu = NSMenu()
        pauseSubmenu.addItem(NSMenuItem(title: "暂停 15 分钟", action: #selector(pause15Minutes), keyEquivalent: ""))
        pauseSubmenu.addItem(NSMenuItem(title: "暂停 1 小时", action: #selector(pause1Hour), keyEquivalent: ""))
        pauseSubmenu.addItem(NSMenuItem(title: "暂停直到恢复", action: #selector(togglePause), keyEquivalent: ""))
        pauseMenuItem.submenu = pauseSubmenu
        menu.addItem(pauseMenuItem)

        let clearItem = NSMenuItem(title: "清除历史记录…", action: #selector(clearHistory), keyEquivalent: "")
        menu.addItem(clearItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(settingsItem)

        let onboardingItem = NSMenuItem(title: "入门指南…", action: #selector(openOnboarding), keyEquivalent: "")
        menu.addItem(onboardingItem)

        let updateItem = NSMenuItem(title: "检查更新…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 PasteFlow", action: #selector(quitApp), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.isVisible = PasteSettings.shared.showMenuBarIcon
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        shelfController.show()
        return true
    }

    public func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let scheme = url.scheme?.lowercased(), scheme == "pasteflow" || scheme == "pasto" else { continue }
            switch url.host?.lowercased() {
            case "stack":
                stackController.show()
            case "search":
                if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
                   let q = comps.queryItems?.first(where: { $0.name == "q" })?.value {
                    shelfController.state.query = q
                }
                shelfController.show()
            default:
                shelfController.show()
            }
        }
    }

    private func setupHotKeys() {
        if hotKeyManager == nil {
            hotKeyManager = HotKeyManager()
        }
        hotKeyManager.unregisterAll()

        if let pasteBinding = PasteSettings.shared.activatePasteShortcut {
            hotKeyManager.register(
                keyCode: pasteBinding.keyCode,
                modifiers: pasteBinding.modifiers
            ) { [weak self] in
                self?.shelfController.toggle()
            }
        }

        if let stackBinding = PasteSettings.shared.activatePasteStackShortcut {
            hotKeyManager.register(
                keyCode: stackBinding.keyCode,
                modifiers: stackBinding.modifiers
            ) { [weak self] in
                self?.stackController.toggle()
            }
        }
    }

    private func observeSettingsChanges() {
        PasteSettings.shared.$activatePasteShortcut
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.setupHotKeys() }
            .store(in: &cancellables)

        PasteSettings.shared.$activatePasteStackShortcut
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.setupHotKeys() }
            .store(in: &cancellables)

        PasteSettings.shared.$showMenuBarIcon
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] show in
                self?.statusItem.isVisible = show
            }
            .store(in: &cancellables)

        PasteSettings.shared.$runInBackground
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { bg in
                NSApp.setActivationPolicy(bg ? .accessory : .regular)
            }
            .store(in: &cancellables)
    }

    @objc private func toggleShelf() {
        shelfController.toggle()
    }

    @objc private func toggleStack() {
        stackController.toggle()
    }

    @objc private func pause15Minutes() {
        monitor.pause(for: 15 * 60)
        updatePauseMenuUI()
    }

    @objc private func pause1Hour() {
        monitor.pause(for: 60 * 60)
        updatePauseMenuUI()
    }

    @objc private func togglePause() {
        if monitor.isPaused {
            monitor.resume()
        } else {
            monitor.pause(for: nil)
        }
        updatePauseMenuUI()
    }

    private func updatePauseMenuUI() {
        if monitor.isPaused {
            pauseMenuItem.title = "恢复捕获"
            pauseMenuItem.submenu = nil
            pauseMenuItem.action = #selector(togglePause)
        } else {
            pauseMenuItem.title = "暂停捕获"
            pauseMenuItem.action = nil
            let sub = NSMenu()
            sub.addItem(NSMenuItem(title: "暂停 15 分钟", action: #selector(pause15Minutes), keyEquivalent: ""))
            sub.addItem(NSMenuItem(title: "暂停 1 小时", action: #selector(pause1Hour), keyEquivalent: ""))
            sub.addItem(NSMenuItem(title: "暂停直到恢复", action: #selector(togglePause), keyEquivalent: ""))
            pauseMenuItem.submenu = sub
        }
        if let button = statusItem.button {
            let symbol = monitor.isPaused ? "pause.circle" : "clipboard.on.clipboard"
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "PasteFlow")
        }
    }

    @objc private func clearHistory() {
        let alert = NSAlert()
        alert.messageText = "您确定要删除剪贴板历史记录吗？"
        alert.informativeText = "已固定的项目和 Pinboards 不会被删除。此操作无法撤销。"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "删除历史")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            storage.clearUnpinnedHistory()
        }
    }

    @objc private func openSettings() {
        settingsController.show()
    }

    @objc private func openOnboarding() {
        onboardingController.show()
    }

    @objc private func checkForUpdates() {
        settingsController.show(tab: .about)
        UpdateManager.shared.checkForUpdates()
    }

    @objc private func quitApp() {
        storage.flush()
        NSApp.terminate(nil)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        storage?.flush()
    }
}
