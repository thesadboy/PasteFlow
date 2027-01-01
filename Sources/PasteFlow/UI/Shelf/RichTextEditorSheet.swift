import AppKit
import SwiftUI

final class TextEditorDraft: ObservableObject {
    @Published var text: String
    @Published var rtfData: Data?
    weak var textView: NSTextView?

    init(_ text: String, rtfData: Data?) {
        self.text = text
        self.rtfData = rtfData
    }

    func toggleBold() {
        guard let tv = textView else { return }
        let range = tv.selectedRange()
        guard range.length > 0, let storage = tv.textStorage else { return }
        storage.beginEditing()
        storage.enumerateAttribute(.font, in: range) { value, subRange, _ in
            let font = (value as? NSFont) ?? NSFont.systemFont(ofSize: 13)
            let fm = NSFontManager.shared
            let newFont = fm.traits(of: font).contains(.boldFontMask)
                ? fm.convert(font, toNotHaveTrait: .boldFontMask)
                : fm.convert(font, toHaveTrait: .boldFontMask)
            storage.addAttribute(.font, value: newFont, range: subRange)
        }
        storage.endEditing()
        syncFromTextView()
    }

    func toggleItalic() {
        guard let tv = textView else { return }
        let range = tv.selectedRange()
        guard range.length > 0, let storage = tv.textStorage else { return }
        storage.beginEditing()
        storage.enumerateAttribute(.font, in: range) { value, subRange, _ in
            let font = (value as? NSFont) ?? NSFont.systemFont(ofSize: 13)
            let fm = NSFontManager.shared
            let newFont = fm.traits(of: font).contains(.italicFontMask)
                ? fm.convert(font, toNotHaveTrait: .italicFontMask)
                : fm.convert(font, toHaveTrait: .italicFontMask)
            storage.addAttribute(.font, value: newFont, range: subRange)
        }
        storage.endEditing()
        syncFromTextView()
    }

    func toggleAttribute(_ key: NSAttributedString.Key) {
        guard let tv = textView else { return }
        let range = tv.selectedRange()
        guard range.length > 0, let storage = tv.textStorage else { return }
        let current = storage.attribute(key, at: range.location, effectiveRange: nil) as? Int ?? 0
        let next = current == 0 ? NSUnderlineStyle.single.rawValue : 0
        storage.addAttribute(key, value: next, range: range)
        syncFromTextView()
    }

    func syncFromTextView() {
        guard let tv = textView else { return }
        text = tv.string
        let full = NSRange(location: 0, length: tv.textStorage?.length ?? 0)
        rtfData = tv.textStorage?.rtf(from: full, documentAttributes: [:])
    }
}

struct TextEditorSheet: View {
    let title: String
    @ObservedObject private var draft: TextEditorDraft
    let onSave: (String, Data?) -> Void
    let onCancel: () -> Void

    init(
        title: String,
        initialText: String,
        initialRTF: Data?,
        onSave: @escaping (String, Data?) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.title = title
        self.draft = TextEditorDraft(initialText, rtfData: initialRTF)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.headline)
                Spacer()
                Button { draft.toggleBold() } label: {
                    Image(systemName: "bold")
                }
                .help("粗体")
                Button { draft.toggleItalic() } label: {
                    Image(systemName: "italic")
                }
                .help("斜体")
                Button { draft.toggleAttribute(.underlineStyle) } label: {
                    Image(systemName: "underline")
                }
                .help("下划线")
                Button { draft.toggleAttribute(.strikethroughStyle) } label: {
                    Image(systemName: "strikethrough")
                }
                .help("删除线")
                Divider().frame(height: 14)
                Button("大写") {
                    draft.text = draft.text.uppercased()
                    draft.textView?.string = draft.text
                    draft.rtfData = nil
                }
                .font(.caption)
                Button("小写") {
                    draft.text = draft.text.lowercased()
                    draft.textView?.string = draft.text
                    draft.rtfData = nil
                }
                .font(.caption)
                Button("去空白") {
                    draft.text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    draft.textView?.string = draft.text
                    draft.rtfData = nil
                }
                .font(.caption)
            }

            RichTextEditorView(draft: draft)
                .frame(width: 500, height: 240)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))

            HStack {
                Text("\(draft.text.count) 字符")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("取消") { onCancel() }
                Button("保存") {
                    draft.syncFromTextView()
                    onSave(draft.text, draft.rtfData)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
    }
}

struct RichTextEditorView: NSViewRepresentable {
    let draft: TextEditorDraft

    func makeCoordinator() -> Coordinator {
        Coordinator(draft: draft)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.isRichText = true
        textView.allowsUndo = true
        textView.font = NSFont.systemFont(ofSize: 13)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.delegate = context.coordinator

        if let rtf = draft.rtfData,
           let attr = NSAttributedString(rtf: rtf, documentAttributes: nil) {
            textView.textStorage?.setAttributedString(attr)
        } else {
            textView.string = draft.text
        }

        draft.textView = textView
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {}

    final class Coordinator: NSObject, NSTextViewDelegate {
        let draft: TextEditorDraft
        init(draft: TextEditorDraft) { self.draft = draft }

        func textDidChange(_ notification: Notification) {
            draft.syncFromTextView()
        }
    }
}

struct FocusableSearchField: NSViewRepresentable {
    @Binding var text: String
    let focusTrigger: Int
    @Binding var isFocused: Bool
    let placeholder: String

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.systemFont(ofSize: 13)
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: FocusableSearchField
        var lastFocusTrigger: Int = 0

        init(_ parent: FocusableSearchField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            if let field = obj.object as? NSTextField {
                parent.text = field.stringValue
            }
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            parent.isFocused = true
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            parent.isFocused = false
        }
    }
}

// MARK: - Standalone Floating Modal Window (Prevents AppKit Sheet from Pushing Shelf Upward)
final class FloatingModalWindow: NSWindow {
    var onCancelShortcut: (() -> Void)?

    override func cancelOperation(_ sender: Any?) {
        onCancelShortcut?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            onCancelShortcut?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class FloatingModalWindowController: NSObject, NSWindowDelegate {
    private var window: FloatingModalWindow?
    private var onDismiss: (() -> Void)?

    var isVisible: Bool {
        window?.isVisible ?? false
    }

    func show<Content: View>(
        title: String,
        aboveShelfFrame shelfFrame: NSRect?,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        closeSilently()
        self.onDismiss = onDismiss

        let hosting = NSHostingController(rootView: content())
        let fittingSize = hosting.sizeThatFits(in: NSSize(width: 600, height: 500))
        let width = max(fittingSize.width, 300)
        let height = max(fittingSize.height, 140)

        let win = FloatingModalWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = title
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.level = .floating
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.contentViewController = hosting
        win.onCancelShortcut = { [weak self] in
            self?.dismiss()
        }

        // Position centered horizontally on the shelf's screen, cleanly above the shelf
        let screen = shelfFrame.flatMap { sf in
            NSScreen.screens.first(where: { $0.frame.intersects(sf) })
        } ?? NSScreen.main ?? NSScreen.screens.first

        if let screen {
            let visible = screen.visibleFrame
            let x = visible.midX - width / 2
            let minY = (shelfFrame?.maxY ?? visible.minY) + 28
            let centeredY = visible.midY - height / 2 + 40
            let y = min(max(minY, centeredY), visible.maxY - height - 24)
            win.setFrameOrigin(NSPoint(x: round(x), y: round(y)))
        } else {
            win.center()
        }

        self.window = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        let callback = onDismiss
        closeSilently()
        callback?()
    }

    func closeSilently() {
        onDismiss = nil
        window?.delegate = nil
        window?.orderOut(nil)
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        let callback = onDismiss
        onDismiss = nil
        window = nil
        callback?()
    }
}

struct RenameItemModalView: View {
    @ObservedObject var state: ShelfState
    let onSave: (String) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("重命名项目")
                .font(.headline)
            TextField("自定义标题（留空恢复默认）", text: $state.renameItemText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
            HStack {
                Button("取消") { onCancel() }
                Spacer()
                Button("保存") { onSave(state.renameItemText) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
    }
}

struct RenamePinboardModalView: View {
    @ObservedObject var state: ShelfState
    let onSave: (String, String) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("编辑 Pinboard")
                .font(.headline)
            TextField("Pinboard 名称", text: $state.renameText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
            HStack(spacing: 8) {
                ForEach(Pinboard.paletteHexes, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 20, height: 20)
                        .overlay(
                            Circle()
                                .stroke(Color.primary, lineWidth: state.renameColorHex == hex ? 2 : 0)
                        )
                        .onTapGesture {
                            state.renameColorHex = hex
                        }
                }
            }
            HStack {
                Button("取消") { onCancel() }
                Spacer()
                Button("保存") { onSave(state.renameText, state.renameColorHex) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
    }
}

