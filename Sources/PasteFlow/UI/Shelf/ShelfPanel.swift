import AppKit
import Combine
import SwiftUI

final class ShelfWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

public final class ShelfState: ObservableObject {
    @Published public var query: String = ""
    @Published public var kindFilter: ClipItemKind? = nil
    @Published public var appFilter: String? = nil
    @Published public var dateFilter: DateFilter = .all
    @Published public var selectedPinboardID: UUID? = nil
    @Published public var selectedIndex: Int = 0 {
        didSet {
            if selectedIndex != oldValue {
                selectionChangedAt = Date()
            }
        }
    }
    @Published public var isShelfVisible: Bool = false
    @Published public var cachedFilteredItems: [ClipItem] = []
    public var selectionChangedAt: Date = .distantPast
    @Published public var isSelecting: Bool = false
    @Published public var selectedItemIDs: Set<UUID> = []
    @Published public var previewItem: ClipItem? = nil
    @Published public var editingItem: ClipItem? = nil
    @Published public var renamingItem: ClipItem? = nil
    @Published public var renameItemText: String = ""
    @Published public var isCreatingTextItem: Bool = false
    @Published public var isSearchExpanded: Bool = false
    @Published public var focusSearchTrigger: Int = 0
    @Published public var isSearchFocused: Bool = false
    @Published public var isPlainTextMode: Bool = false
    @Published public var isHoveringMoreButton: Bool = false
    public var isMenuOpen: Bool = false
    public var menuClosedAt: Date = .distantPast
    @Published public var draggingItemID: UUID? = nil
    @Published public var hoveredDropPinboardID: UUID? = nil
    public var cardMidXByID: [UUID: CGFloat] = [:]
    public var lastTapItemID: UUID? = nil
    public var lastTapTime: Date = .distantPast
    @Published public var newPinboardName: String = ""
    @Published public var newPinboardColor: String = Pinboard.paletteHexes[0]
    @Published public var renamingPinboard: Pinboard? = nil
    @Published public var renameText: String = ""
    @Published public var renameColorHex: String = Pinboard.paletteHexes[0]

    public init() {}
}

public final class ShelfPanelController: NSObject, NSWindowDelegate {
    private var panel: ShelfWindow?
    private var previewController: PreviewPanelController?
    private var moreMenuController = MoreMenuPanelController()
    private var modalController = FloatingModalWindowController()
    private let storage: StorageService
    private let monitor: ClipboardMonitor
    private let settings: PasteSettings
    public let state = ShelfState()

    private var previousApp: NSRunningApplication?
    private var keyMonitor: Any?
    private var isMenuTracking: Bool = false
    private var cancellables: Set<AnyCancellable> = []
    private let onOpenSettings: () -> Void
    private let onOpenAbout: () -> Void
    private let onOpenHelp: () -> Void

    public init(
        storage: StorageService,
        monitor: ClipboardMonitor,
        settings: PasteSettings = .shared,
        onOpenSettings: @escaping () -> Void,
        onOpenAbout: @escaping () -> Void = {},
        onOpenHelp: @escaping () -> Void = {}
    ) {
        self.storage = storage
        self.monitor = monitor
        self.settings = settings
        self.onOpenSettings = onOpenSettings
        self.onOpenAbout = onOpenAbout
        self.onOpenHelp = onOpenHelp
        super.init()

        NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            .sink { [weak self] _ in
                self?.isMenuTracking = true
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)
            .sink { [weak self] _ in
                self?.isMenuTracking = false
            }
            .store(in: &cancellables)

        settings.$showInScreenSharing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] show in
                self?.panel?.sharingType = show ? .readOnly : .none
            }
            .store(in: &cancellables)

        state.$previewItem
            .receive(on: DispatchQueue.main)
            .sink { [weak self] item in
                guard let self else { return }
                if let item, let shelfFrame = self.panel?.frame {
                    self.showFloatingPreview(for: item, above: shelfFrame)
                } else {
                    self.previewController?.hide()
                }
            }
            .store(in: &cancellables)

        state.$editingItem
            .receive(on: DispatchQueue.main)
            .sink { [weak self] item in
                guard let self else { return }
                if let item {
                    self.presentEditTextModal(for: item)
                }
            }
            .store(in: &cancellables)

        state.$isCreatingTextItem
            .receive(on: DispatchQueue.main)
            .sink { [weak self] creating in
                guard let self, creating else { return }
                self.presentNewTextModal()
            }
            .store(in: &cancellables)

        state.$renamingItem
            .receive(on: DispatchQueue.main)
            .sink { [weak self] item in
                guard let self, let item else { return }
                self.presentRenameItemModal(for: item)
            }
            .store(in: &cancellables)

        state.$renamingPinboard
            .receive(on: DispatchQueue.main)
            .sink { [weak self] board in
                guard let self, let board else { return }
                self.presentRenamePinboardModal(for: board)
            }
            .store(in: &cancellables)

        // Reactive filteredItems cache: only recomputes when items or filter criteria change
        let primaryFilters = Publishers.CombineLatest4(
            storage.$items,
            state.$query,
            state.$kindFilter,
            state.$selectedPinboardID
        )
        let secondaryFilters = Publishers.CombineLatest(
            state.$appFilter,
            state.$dateFilter
        )
        Publishers.CombineLatest(primaryFilters, secondaryFilters)
            .sink { [weak self] primary, secondary in
                guard let self else { return }
                let (items, query, kind, pinboardID) = primary
                let (app, date) = secondary
                let filtered = self.storage.filteredItems(
                    from: items,
                    query: query,
                    kindFilter: kind,
                    pinboardID: pinboardID,
                    appFilter: app,
                    dateFilter: date
                )
                self.state.cachedFilteredItems = filtered
                if !filtered.isEmpty && self.state.selectedIndex >= filtered.count {
                    self.state.selectedIndex = max(0, filtered.count - 1)
                }
            }
            .store(in: &cancellables)
    }

    private func presentNewTextModal() {
        modalController.show(
            title: "新文本项",
            aboveShelfFrame: panel?.frame,
            onDismiss: { [weak self] in
                self?.state.isCreatingTextItem = false
                self?.refocusShelfIfVisible()
            }
        ) { [weak self] in
            TextEditorSheet(
                title: "新文本项",
                initialText: "",
                initialRTF: nil,
                onSave: { newText, newRTF in
                    guard let self else { return }
                    let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let kind: ClipItemKind = newRTF == nil && ColorParser.parse(trimmed) != nil
                            ? .color
                            : (newRTF == nil && StorageService.isWebURL(trimmed) ? .link : .text)
                        let newItem = ClipItem(
                            kind: kind,
                            title: String(trimmed.prefix(80)),
                            textContent: trimmed,
                            rtfData: newRTF,
                            urlString: kind == .link ? trimmed : nil,
                            colorHex: kind == .color ? ColorParser.parse(trimmed)?.hex : nil,
                            sourceAppName: "PasteFlow",
                            sourceAppBundleID: Bundle.main.bundleIdentifier,
                            pinboardIDs: self.state.selectedPinboardID.map { [$0] } ?? [],
                            contentHash: StorageService.sha256Hex(Data(trimmed.utf8))
                        )
                        self.storage.addOrBumpItem(newItem)
                    }
                    self.modalController.dismiss()
                },
                onCancel: {
                    self?.modalController.dismiss()
                }
            )
        }
    }

    private func presentEditTextModal(for item: ClipItem) {
        modalController.show(
            title: "编辑文本项",
            aboveShelfFrame: panel?.frame,
            onDismiss: { [weak self] in
                self?.state.editingItem = nil
                self?.refocusShelfIfVisible()
            }
        ) { [weak self] in
            TextEditorSheet(
                title: "编辑文本项",
                initialText: item.textContent ?? "",
                initialRTF: self?.storage.loadRTF(for: item),
                onSave: { newText, newRTF in
                    self?.storage.updateTextItem(item.id, newText: newText, rtfData: newRTF)
                    self?.modalController.dismiss()
                },
                onCancel: {
                    self?.modalController.dismiss()
                }
            )
        }
    }

    private func presentRenameItemModal(for item: ClipItem) {
        let state = self.state
        modalController.show(
            title: "重命名项目",
            aboveShelfFrame: panel?.frame,
            onDismiss: { [weak self] in
                self?.state.renamingItem = nil
                self?.refocusShelfIfVisible()
            }
        ) { [weak self] in
            RenameItemModalView(
                state: state,
                onSave: { newName in
                    self?.storage.renameItem(item.id, customTitle: newName)
                    self?.modalController.dismiss()
                },
                onCancel: {
                    self?.modalController.dismiss()
                }
            )
        }
    }

    private func presentRenamePinboardModal(for board: Pinboard) {
        let state = self.state
        modalController.show(
            title: "编辑 Pinboard",
            aboveShelfFrame: panel?.frame,
            onDismiss: { [weak self] in
                self?.state.renamingPinboard = nil
                self?.refocusShelfIfVisible()
            }
        ) { [weak self] in
            RenamePinboardModalView(
                state: state,
                onSave: { name, colorHex in
                    self?.storage.renamePinboard(board.id, newName: name, colorHex: colorHex)
                    self?.modalController.dismiss()
                },
                onCancel: {
                    self?.modalController.dismiss()
                }
            )
        }
    }

    private func refocusShelfIfVisible() {
        if let panel, panel.isVisible {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    public func windowDidResignKey(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible else { return }
            if self.isMenuTracking || self.moreMenuController.isVisible || self.modalController.isVisible || (self.previewController?.isVisible ?? false) {
                return
            }
            if self.state.editingItem != nil || self.state.renamingItem != nil || self.state.isCreatingTextItem || self.state.renamingPinboard != nil {
                return
            }
            if let keyWin = NSApp.keyWindow, keyWin == self.panel || keyWin.sheetParent == self.panel {
                return
            }
            self.hide()
        }
    }

    private func showFloatingPreview(for item: ClipItem, above shelfFrame: NSRect) {
        if previewController == nil {
            previewController = PreviewPanelController(
                storage: storage,
                onPaste: { [weak self] pastedItem, plain in
                    self?.performPaste(item: pastedItem, asPlainText: plain)
                },
                onEdit: { [weak self] editItem in
                    self?.state.previewItem = nil
                    self?.state.editingItem = editItem
                },
                onClose: { [weak self] in
                    if self?.state.previewItem != nil {
                        self?.state.previewItem = nil
                    }
                }
            )
        }
        let anchorScreenX: CGFloat
        if let localMidX = state.cardMidXByID[item.id] {
            anchorScreenX = shelfFrame.minX + localMidX
        } else {
            anchorScreenX = shelfFrame.midX
        }
        previewController?.show(item: item, aboveShelfFrame: shelfFrame, anchorScreenX: anchorScreenX)
    }

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    public func show() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }

        if panel == nil {
            createPanel()
        }
        guard let panel else { return }

        state.selectedIndex = 0
        state.isShelfVisible = true
        state.selectionChangedAt = Date().addingTimeInterval(0.12)
        state.previewItem = nil
        state.editingItem = nil
        state.renamingItem = nil
        state.isCreatingTextItem = false

        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        if let screen = targetScreen {
            let fullFrame = screen.frame
            let inset: CGFloat = 10
            let height: CGFloat = 318
            let startRect = NSRect(
                x: fullFrame.minX + inset,
                y: fullFrame.minY - height * 0.45,
                width: fullFrame.width - inset * 2,
                height: height
            )
            let targetRect = NSRect(
                x: fullFrame.minX + inset,
                y: fullFrame.minY + inset,
                width: fullFrame.width - inset * 2,
                height: height
            )
            panel.alphaValue = 0.0
            panel.setFrame(startRect, display: true)
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
                panel.animator().setFrame(targetRect, display: true)
                panel.animator().alphaValue = 1.0
            }
        } else {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        }
        installEventMonitors()
    }

    public func hide() {
        moreMenuController.hide()
        previewController?.hide()
        modalController.closeSilently()
        state.isShelfVisible = false
        state.previewItem = nil
        state.isSearchExpanded = false
        state.isSearchFocused = false
        state.query = ""
        state.kindFilter = nil
        state.appFilter = nil
        state.dateFilter = .all
        removeEventMonitors()
        guard let panel, panel.isVisible else { return }
        let current = panel.frame
        let endRect = NSRect(
            x: current.minX,
            y: current.minY - current.height * 0.35,
            width: current.width,
            height: current.height
        )
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(endRect, display: true)
            panel.animator().alphaValue = 0.0
        }, completionHandler: {
            panel.orderOut(nil)
            panel.alphaValue = 1.0
        })
    }

    private func createPanel() {
        let p = ShelfWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 318),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        p.delegate = self
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.sharingType = settings.showInScreenSharing ? .readOnly : .none
        p.isReleasedWhenClosed = false

        let effectView = NSVisualEffectView(frame: p.contentView?.bounds ?? .zero)
        effectView.autoresizingMask = [.width, .height]
        effectView.material = .fullScreenUI
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 18
        effectView.layer?.masksToBounds = true

        let rootView = ShelfView(
            storage: storage,
            monitor: monitor,
            settings: settings,
            state: state,
            targetAppName: { [weak self] in
                self?.previousApp?.localizedName ?? "当前应用"
            },
            onPaste: { [weak self] item, plainText in
                self?.performPaste(item: item, asPlainText: plainText)
            },
            onCopyOnly: { [weak self] item, plainText in
                self?.monitor.writeToPasteboard(item, asPlainText: plainText)
                self?.hide()
            },
            onOpenSettings: { [weak self] in
                self?.hide()
                self?.onOpenSettings()
            },
            onToggleMoreMenu: { [weak self] in
                guard let self, let shelfWin = self.panel else { return }
                self.moreMenuController.toggle(
                    parentShelf: shelfWin,
                    monitor: self.monitor,
                    onOpenAbout: { [weak self] in
                        self?.hide()
                        self?.onOpenAbout()
                    },
                    onNewText: { [weak self] in
                        self?.state.isCreatingTextItem = true
                    },
                    onOpenSettings: { [weak self] in
                        self?.hide()
                        self?.onOpenSettings()
                    },
                    onOpenHelp: { [weak self] in
                        self?.hide()
                        self?.onOpenHelp()
                    },
                    onDismissShelf: { [weak self] in
                        self?.hide()
                    }
                )
            },
            onDismiss: { [weak self] in
                self?.hide()
            }
        )

        let hosting = NSHostingView(rootView: rootView)
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = effectView.bounds
        effectView.addSubview(hosting)
        p.contentView = effectView
        p.invalidateShadow()
        self.panel = p
    }

    private func performPaste(item: ClipItem, asPlainText: Bool) {
        let target = previousApp
        hide()
        monitor.paste(item, asPlainText: asPlainText, targetApp: target)
    }

    private func installEventMonitors() {
        removeEventMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            if self.handleKeyDown(event) {
                return nil
            }
            return event
        }
    }

    private func removeEventMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // If preview or modal is open, Esc or Space closes preview
        if state.previewItem != nil {
            if event.keyCode == 53 || (event.keyCode == 49 && !state.isSearchFocused) {
                state.previewItem = nil
                return true
            }
            return false
        }
        if modalController.isVisible || state.editingItem != nil || state.renamingItem != nil || state.isCreatingTextItem || state.renamingPinboard != nil {
            if event.keyCode == 53 {
                modalController.dismiss()
                return true
            }
            return false
        }

        let items = state.cachedFilteredItems

        // Esc
        if event.keyCode == 53 {
            if moreMenuController.isVisible {
                moreMenuController.hide()
                return true
            }
            if state.isSelecting {
                state.isSelecting = false
                state.selectedItemIDs.removeAll()
                return true
            }
            hide()
            return true
        }

        // Cmd+A -> Select All (when search is not focused)
        if flags == .command && event.charactersIgnoringModifiers?.lowercased() == "a" && !state.isSearchFocused {
            state.isSelecting = true
            state.selectedItemIDs = Set(items.map(\.id))
            return true
        }

        // Cmd+O -> Open selected link in browser
        if flags == .command && event.charactersIgnoringModifiers?.lowercased() == "o" {
            if items.indices.contains(state.selectedIndex),
               items[state.selectedIndex].kind == .link,
               let urlStr = items[state.selectedIndex].urlString,
               let url = URL(string: urlStr) {
                hide()
                NSWorkspace.shared.open(url)
                return true
            }
        }

        // Cmd+F -> expand & focus search
        if flags == .command && event.charactersIgnoringModifiers?.lowercased() == "f" {
            state.isSearchExpanded = true
            state.focusSearchTrigger += 1
            return true
        }

        // Quick Paste (1..9 with configured modifier: ⌘ / ⌥ / ⌃)
        let quickPasteKeyCodes: [UInt16: Int] = [
            18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8
        ]
        if let qpFlag = settings.quickPasteModifier.eventFlag,
           flags == qpFlag,
           let idx = quickPasteKeyCodes[event.keyCode],
           items.indices.contains(idx) {
            performPaste(item: items[idx], asPlainText: state.isPlainTextMode)
            return true
        }

        // Custom shortcuts: Previous / Next Pinboard
        let carbonMods = ShortcutBinding.carbonModifiers(from: flags)
        let keyCode32 = UInt32(event.keyCode)
        if let prev = settings.previousPinboardShortcut,
           keyCode32 == prev.keyCode && carbonMods == prev.modifiers {
            cyclePinboard(delta: -1)
            return true
        }
        if let next = settings.nextPinboardShortcut,
           keyCode32 == next.keyCode && carbonMods == next.modifiers {
            cyclePinboard(delta: 1)
            return true
        }

        // Left / Right arrows
        if event.keyCode == 123 { // Left
            if !items.isEmpty {
                state.selectedIndex = max(0, state.selectedIndex - 1)
            }
            return true
        }
        if event.keyCode == 124 { // Right
            if !items.isEmpty {
                state.selectedIndex = min(items.count - 1, state.selectedIndex + 1)
            }
            return true
        }

        // Return (with Plain Text Modifier held -> Plain Text Paste)
        if event.keyCode == 36 || event.keyCode == 76 {
            if items.indices.contains(state.selectedIndex) {
                let modifierHeld = settings.plainTextModifier.eventFlag.map { flags.contains($0) } ?? false
                let plain = modifierHeld || state.isPlainTextMode
                performPaste(item: items[state.selectedIndex], asPlainText: plain)
                return true
            }
        }

        // Cmd+Backspace -> Delete selected item
        if flags == .command && event.keyCode == 51 {
            if items.indices.contains(state.selectedIndex) {
                storage.deleteItem(items[state.selectedIndex].id)
                let newCount = max(0, items.count - 1)
                state.selectedIndex = min(state.selectedIndex, max(0, newCount - 1))
                return true
            }
        }

        // Space -> QuickLook for files, or Quick Preview for other items (when search field is not focused)
        if event.keyCode == 49 && !state.isSearchFocused {
            if items.indices.contains(state.selectedIndex) {
                let item = items[state.selectedIndex]
                if item.kind == .files, let paths = item.filePaths, !paths.isEmpty {
                    QuickLookController.shared.preview(urls: paths.map { URL(fileURLWithPath: $0) })
                } else {
                    state.previewItem = item
                }
                return true
            }
        }

        return false
    }

    private func cyclePinboard(delta: Int) {
        let boardIDs: [UUID?] = [nil] + storage.pinboards.map { Optional($0.id) }
        guard !boardIDs.isEmpty else { return }
        let currentIdx = boardIDs.firstIndex(of: state.selectedPinboardID) ?? 0
        let nextIdx = (currentIdx + delta + boardIDs.count) % boardIDs.count
        state.selectedPinboardID = boardIDs[nextIdx]
    }
}
