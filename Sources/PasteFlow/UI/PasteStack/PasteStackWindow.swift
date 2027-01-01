import AppKit
import SwiftUI

public final class PasteStackPanelController {
    private var panel: NSPanel?
    private let stackModel: PasteStackModel
    private let monitor: ClipboardMonitor
    private let onClose: () -> Void

    public init(stackModel: PasteStackModel, monitor: ClipboardMonitor, onClose: @escaping () -> Void) {
        self.stackModel = stackModel
        self.monitor = monitor
        self.onClose = onClose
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
        if panel == nil {
            createPanel()
        }
        guard let panel else { return }
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let frame = screen.visibleFrame
            let width: CGFloat = 310
            let height: CGFloat = 400
            let x = frame.maxX - width - 20
            let y = frame.minY + 24
            panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        }
        panel.orderFrontRegardless()
    }

    public func hide() {
        panel?.orderOut(nil)
        onClose()
    }

    private func createPanel() {
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 310, height: 400),
            styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.title = "Paste Stack"
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.sharingType = PasteSettings.shared.showInScreenSharing ? .readOnly : .none
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false

        let effectView = NSVisualEffectView(frame: p.contentView?.bounds ?? .zero)
        effectView.autoresizingMask = [.width, .height]
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active

        let rootView = PasteStackHUDView(
            stackModel: stackModel,
            onPasteNext: { [weak self] in
                guard let self, let next = self.stackModel.popNext() else { return }
                let front = NSWorkspace.shared.frontmostApplication
                self.monitor.paste(next, asPlainText: false, targetApp: front)
            },
            onClose: { [weak self] in
                self?.hide()
            }
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = effectView.bounds
        effectView.addSubview(hosting)
        p.contentView = effectView
        self.panel = p
    }
}

struct PasteStackHUDView: View {
    @ObservedObject var stackModel: PasteStackModel
    let onPasteNext: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Spacer().frame(width: 24) // room for close traffic light
                Text("Paste Stack")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button {
                    stackModel.isRecording.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(stackModel.isRecording ? Color.red : Color.secondary)
                            .frame(width: 7, height: 7)
                        Text(stackModel.isRecording ? "录制中" : "已暂停")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(stackModel.isRecording ? Color.red.opacity(0.18) : Color.primary.opacity(0.08))
                    .foregroundColor(stackModel.isRecording ? .red : .secondary)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                if !stackModel.queue.isEmpty {
                    Button("清空") {
                        stackModel.clear()
                    }
                    .font(.system(size: 11.5))
                    .buttonStyle(.plain)
                    .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 10)

            Divider().opacity(0.35)

            if stackModel.queue.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "square.stack.3d.up")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary)
                    Text("Paste Stack 为空")
                        .font(.system(size: 14, weight: .semibold))
                    Text("开启录制后按顺序复制内容，\n每次粘贴将按先进先出顺序依次弹出。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(stackModel.queue.enumerated()), id: \.element.id) { index, item in
                            HStack(spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .frame(width: 22, height: 22)
                                    .background(index == 0 ? Color.accentColor : Color.primary.opacity(0.12))
                                    .foregroundColor(index == 0 ? .white : .primary)
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.customTitle ?? item.title.replacingOccurrences(of: "\n", with: " "))
                                        .font(.system(size: 12.5, weight: index == 0 ? .semibold : .regular))
                                        .lineLimit(1)
                                    Text("\(item.kind.displayName) · \(item.sourceAppName)")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.secondary)
                                }

                                Spacer()

                                Button {
                                    stackModel.remove(at: index)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.primary.opacity(index == 0 ? 0.11 : 0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(index == 0 ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1.2)
                            )
                        }
                    }
                    .padding(12)
                }
            }

            Divider().opacity(0.35)

            HStack {
                Text("共 \(stackModel.queue.count) 项")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Spacer()
                Button("粘贴下一项") {
                    onPasteNext()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(stackModel.queue.isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}
