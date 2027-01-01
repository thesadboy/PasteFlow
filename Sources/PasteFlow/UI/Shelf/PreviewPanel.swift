import AppKit
import SwiftUI

public final class PreviewPanelController {
    private var panel: KeyablePanel?
    private let storage: StorageService
    private let onPaste: (ClipItem, Bool) -> Void
    private let onEdit: (ClipItem) -> Void
    private let onClose: () -> Void

    public init(
        storage: StorageService,
        onPaste: @escaping (ClipItem, Bool) -> Void,
        onEdit: @escaping (ClipItem) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.storage = storage
        self.onPaste = onPaste
        self.onEdit = onEdit
        self.onClose = onClose
    }

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public func contains(screenPoint: NSPoint) -> Bool {
        guard let panel, panel.isVisible else { return false }
        return panel.frame.contains(screenPoint)
    }

    public func show(item: ClipItem, aboveShelfFrame shelfFrame: NSRect, anchorScreenX: CGFloat) {
        if panel == nil {
            let p = KeyablePanel(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 390),
                styleMask: [.nonactivatingPanel, .borderless],
                backing: .buffered,
                defer: false
            )
            p.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
            p.isFloatingPanel = true
            p.hidesOnDeactivate = false
            p.worksWhenModal = true
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.sharingType = PasteSettings.shared.showInScreenSharing ? .readOnly : .none
            p.isReleasedWhenClosed = false
            self.panel = p
        }

        guard let panel else { return }

        let width: CGFloat = 460
        let height: CGFloat = 390
        let x = anchorScreenX - width / 2
        let y = shelfFrame.maxY + 8

        // Clamp within visible screen bounds
        let screenFrame = NSScreen.screens.first(where: { $0.frame.intersects(shelfFrame) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? shelfFrame
        let clampedX = min(max(x, screenFrame.minX + 12), screenFrame.maxX - width - 12)
        let clampedY = min(y, screenFrame.maxY - height - 12)

        let effectView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        effectView.autoresizingMask = [.width, .height]
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 14
        effectView.layer?.masksToBounds = true

        let uiState = PreviewUIState()
        let rootView = FloatingPreviewView(
            item: item,
            storage: storage,
            uiState: uiState,
            onPaste: { [weak self] plain in
                self?.hide()
                self?.onPaste(item, plain)
            },
            onEdit: { [weak self] in
                self?.hide()
                self?.onEdit(item)
            },
            onClose: { [weak self] in
                self?.hide()
            }
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = effectView.bounds
        effectView.addSubview(hosting)
        panel.contentView = effectView

        panel.setFrame(NSRect(x: clampedX, y: clampedY, width: width, height: height), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 1
        }
    }

    public func hide() {
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
        onClose()
    }
}

final class PreviewUIState: ObservableObject {
    @Published var showOCROverlay: Bool = false
}

struct FloatingPreviewView: View {
    let item: ClipItem
    @ObservedObject var storage: StorageService
    @ObservedObject var uiState: PreviewUIState
    let onPaste: (Bool) -> Void
    let onEdit: () -> Void
    let onClose: () -> Void

    private var currentItem: ClipItem {
        storage.items.first(where: { $0.id == item.id }) ?? item
    }

    var body: some View {
        VStack(spacing: 0) {
            // Paste-style Top Bar: ⊗ Title ... Rotate / Share / 编辑
            HStack(spacing: 8) {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)

                Text(currentItem.customTitle ?? currentItem.kind.displayName)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)

                Spacer()

                if currentItem.kind == .image {
                    Button {
                        storage.rotateImage(currentItem.id, clockwise: false)
                    } label: {
                        Image(systemName: "rotate.left")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)
                    .help("向左旋转")

                    Button {
                        storage.rotateImage(currentItem.id, clockwise: true)
                    } label: {
                        Image(systemName: "rotate.right")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)
                    .help("向右旋转")
                }

                Button {
                    shareCurrentItem()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .help("分享")

                if currentItem.kind == .text || currentItem.kind == .link || currentItem.kind == .color {
                    Button("编辑") {
                        onEdit()
                    }
                    .font(.system(size: 12, weight: .medium))
                    .buttonStyle(.plain)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            Divider().opacity(0.35)

            // Body
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    if currentItem.kind == .image, let img = storage.loadImage(for: currentItem) {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(nsImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                            if uiState.showOCROverlay, let ocr = currentItem.ocrText, !ocr.isEmpty {
                                Divider()
                                Text("OCR 识别文本")
                                    .font(.caption.bold())
                                    .foregroundColor(.secondary)
                                Text(ocr)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(12)
                    } else if currentItem.kind == .color, let parsed = ColorParser.parse(currentItem.colorHex ?? "") {
                        VStack(spacing: 14) {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(parsed.swiftUIColor)
                                .frame(height: 160)
                            Text("\(parsed.hex)   ·   \(parsed.rgbString)   ·   \(parsed.hslString)")
                                .font(.system(.body, design: .monospaced))
                                .textSelection(.enabled)
                            Text(parsed.swiftUICodeString)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                                .textSelection(.enabled)
                        }
                        .padding(16)
                    } else if currentItem.kind == .files {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(currentItem.filePaths ?? [], id: \.self) { path in
                                Text(path)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                    } else {
                        Text(currentItem.textContent ?? currentItem.urlString ?? currentItem.title)
                            .font(.system(size: 13))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                    }
                }

                // Live Text / OCR button at bottom-right of image preview (matching Paste)
                if currentItem.kind == .image, currentItem.ocrText != nil {
                    Button {
                        uiState.showOCROverlay.toggle()
                    } label: {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(uiState.showOCROverlay ? .white : .primary)
                            .frame(width: 28, height: 28)
                            .background(uiState.showOCROverlay ? Color.accentColor : Color.black.opacity(0.55))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                    .help("显示/隐藏图片 OCR 识别文字")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.28))

            Divider().opacity(0.35)

            // Footer
            HStack {
                Text(footerSummary)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Spacer()
                Button("以纯文本粘贴") { onPaste(true) }
                    .controlSize(.small)
                Button("粘贴") { onPaste(false) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 0.75)
        )
    }

    private var footerSummary: String {
        switch currentItem.kind {
        case .image:
            if let w = currentItem.imageWidth, let h = currentItem.imageHeight {
                return "\(w) × \(h)"
            }
            return "图片"
        case .text:
            return "\(currentItem.textContent?.count ?? 0) 个字符"
        case .link:
            return URL(string: currentItem.urlString ?? "")?.host ?? "链接"
        case .color:
            return currentItem.colorHex ?? "颜色"
        case .files:
            return "\(currentItem.filePaths?.count ?? 0) 个文件"
        }
    }

    private func shareCurrentItem() {
        var shareItems: [Any] = []
        switch currentItem.kind {
        case .image:
            if let img = storage.loadImage(for: currentItem) { shareItems.append(img) }
        case .files:
            shareItems.append(contentsOf: (currentItem.filePaths ?? []).map { URL(fileURLWithPath: $0) })
        case .link:
            if let u = currentItem.urlString.flatMap(URL.init(string:)) { shareItems.append(u) }
        case .text, .color:
            if let t = currentItem.textContent { shareItems.append(t) }
        }
        guard !shareItems.isEmpty, let win = NSApp.keyWindow, let view = win.contentView else { return }
        let picker = NSSharingServicePicker(items: shareItems)
        picker.show(relativeTo: NSRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1), of: view, preferredEdge: .minY)
    }
}

