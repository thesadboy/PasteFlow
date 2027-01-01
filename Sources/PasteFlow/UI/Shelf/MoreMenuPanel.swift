import AppKit
import SwiftUI

// MARK: - Multi-Monitor Safe Floating More Menu Panel (with Hover Submenu for 暂停 Paste)
public final class MoreMenuPanelController: NSObject, NSWindowDelegate {
    private var panel: ShelfWindow?
    private var submenuPanel: ShelfWindow?
    private weak var parentShelf: NSWindow?
    private var onClickOutsideAll: (() -> Void)?

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public func contains(screenPoint: NSPoint) -> Bool {
        if let panel, panel.isVisible, panel.frame.contains(screenPoint) { return true }
        if let submenuPanel, submenuPanel.isVisible, submenuPanel.frame.contains(screenPoint) { return true }
        return false
    }

    public func toggle(
        parentShelf: NSWindow,
        monitor: ClipboardMonitor,
        onOpenAbout: @escaping () -> Void,
        onNewText: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenHelp: @escaping () -> Void,
        onDismissShelf: @escaping () -> Void
    ) {
        if isVisible {
            hide()
            return
        }
        show(
            parentShelf: parentShelf,
            monitor: monitor,
            onOpenAbout: onOpenAbout,
            onNewText: onNewText,
            onOpenSettings: onOpenSettings,
            onOpenHelp: onOpenHelp,
            onDismissShelf: onDismissShelf
        )
    }

    public func show(
        parentShelf: NSWindow,
        monitor: ClipboardMonitor,
        onOpenAbout: @escaping () -> Void,
        onNewText: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenHelp: @escaping () -> Void,
        onDismissShelf: @escaping () -> Void
    ) {
        self.parentShelf = parentShelf
        self.onClickOutsideAll = onDismissShelf

        if panel == nil {
            let p = ShelfWindow(
                contentRect: NSRect(x: 0, y: 0, width: 196, height: 214),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            p.delegate = self
            p.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.sharingType = PasteSettings.shared.showInScreenSharing ? .readOnly : .none
            p.isReleasedWhenClosed = false
            self.panel = p
        }
        guard let panel else { return }

        let shelfFrame = parentShelf.frame
        let width: CGFloat = 196
        let height: CGFloat = 214
        let x = shelfFrame.maxX - width - 14
        let y = shelfFrame.maxY - height - 36

        let effectView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        effectView.autoresizingMask = [.width, .height]
        effectView.material = .menu
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 10
        effectView.layer?.masksToBounds = true

        let menuView = FloatingMoreMenuView(
            monitor: monitor,
            onOpenAbout: { [weak self] in self?.hide(); onOpenAbout() },
            onNewText: { [weak self] in self?.hide(); onNewText() },
            onOpenSettings: { [weak self] in self?.hide(); onOpenSettings() },
            onOpenHelp: { [weak self] in self?.hide(); onOpenHelp() },
            onResume: { [weak self] in
                self?.hide()
                monitor.resume()
            },
            onHoverPauseSubmenu: { [weak self] hovering in
                guard let self else { return }
                if hovering {
                    self.showPauseSubmenu(monitor: monitor)
                }
            },
            onHoverOtherRow: { [weak self] in
                self?.hideSubmenu()
            },
            onQuit: { [weak self] in
                self?.hide()
                onDismissShelf()
                NSApp.terminate(nil)
            }
        )
        let hosting = NSHostingView(rootView: menuView)
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = effectView.bounds
        effectView.addSubview(hosting)
        panel.contentView = effectView

        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func showPauseSubmenu(monitor: ClipboardMonitor) {
        guard let mainPanel = panel else { return }
        if submenuPanel == nil {
            let sp = ShelfWindow(
                contentRect: NSRect(x: 0, y: 0, width: 148, height: 96),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            sp.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
            sp.isOpaque = false
            sp.backgroundColor = .clear
            sp.hasShadow = true
            sp.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            sp.sharingType = PasteSettings.shared.showInScreenSharing ? .readOnly : .none
            sp.isReleasedWhenClosed = false
            self.submenuPanel = sp
        }
        guard let submenuPanel else { return }

        let width: CGFloat = 148
        let height: CGFloat = 96
        // Open to the left of the main menu so it stays cleanly inside the screen
        let x = mainPanel.frame.minX - width - 2
        let y = mainPanel.frame.minY + 18

        let effectView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        effectView.autoresizingMask = [.width, .height]
        effectView.material = .menu
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 10
        effectView.layer?.masksToBounds = true

        let subView = VStack(alignment: .leading, spacing: 2) {
            MenuRowButton(title: "暂停 15 分钟") { [weak self] in
                self?.hide()
                monitor.pause(for: 15 * 60)
            }
            MenuRowButton(title: "暂停 1 小时") { [weak self] in
                self?.hide()
                monitor.pause(for: 60 * 60)
            }
            MenuRowButton(title: "暂停直到恢复") { [weak self] in
                self?.hide()
                monitor.pause(for: nil)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 0.75)
        )

        let hosting = NSHostingView(rootView: subView)
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = effectView.bounds
        effectView.addSubview(hosting)
        submenuPanel.contentView = effectView

        submenuPanel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        submenuPanel.orderFrontRegardless()
    }

    private func hideSubmenu() {
        submenuPanel?.orderOut(nil)
    }

    public func hide() {
        hideSubmenu()
        panel?.orderOut(nil)
    }

    public func windowDidResignKey(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible else { return }
            if let keyWin = NSApp.keyWindow, keyWin == self.submenuPanel {
                return
            }
            self.hide()
            if NSApp.keyWindow != self.parentShelf {
                self.onClickOutsideAll?()
            }
        }
    }
}

struct FloatingMoreMenuView: View {
    @ObservedObject var monitor: ClipboardMonitor
    let onOpenAbout: () -> Void
    let onNewText: () -> Void
    let onOpenSettings: () -> Void
    let onOpenHelp: () -> Void
    let onResume: () -> Void
    let onHoverPauseSubmenu: (Bool) -> Void
    let onHoverOtherRow: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            MenuRowButton(title: "关于 PasteFlow", onHoverChange: { if $0 { onHoverOtherRow() } }, action: onOpenAbout)

            Divider().opacity(0.35).padding(.vertical, 3)

            MenuRowButton(title: "新文本项", shortcut: "⌘N", onHoverChange: { if $0 { onHoverOtherRow() } }, action: onNewText)
            MenuRowButton(title: "设置…", shortcut: "⌘,", onHoverChange: { if $0 { onHoverOtherRow() } }, action: onOpenSettings)

            Divider().opacity(0.35).padding(.vertical, 3)

            MenuRowButton(title: "帮助", onHoverChange: { if $0 { onHoverOtherRow() } }, action: onOpenHelp)

            Divider().opacity(0.35).padding(.vertical, 3)

            if monitor.isPaused {
                MenuRowButton(title: "恢复 PasteFlow", onHoverChange: { if $0 { onHoverOtherRow() } }, action: onResume)
            } else {
                MenuRowButton(
                    title: "暂停 PasteFlow",
                    hasSubmenu: true,
                    onHoverChange: onHoverPauseSubmenu,
                    action: { onHoverPauseSubmenu(true) }
                )
            }

            MenuRowButton(title: "退出 PasteFlow", shortcut: "⌘Q", onHoverChange: { if $0 { onHoverOtherRow() } }, action: onQuit)
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 0.75)
        )
    }
}

final class MenuRowHoverState: ObservableObject {
    @Published var isHovering: Bool = false
}

struct MenuRowButton: View {
    let title: String
    var shortcut: String? = nil
    var hasSubmenu: Bool = false
    var onHoverChange: ((Bool) -> Void)? = nil
    let action: () -> Void
    @ObservedObject private var hover = MenuRowHoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13))
                Spacer()
                if hasSubmenu {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(hover.isHovering ? .white.opacity(0.9) : .secondary)
                } else if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 11.5))
                        .foregroundColor(hover.isHovering ? .white.opacity(0.85) : .secondary)
                }
            }
            .foregroundColor(hover.isHovering ? .white : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hover.isHovering ? Color.accentColor : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hover.isHovering = hovering
            onHoverChange?(hovering)
        }
    }
}
