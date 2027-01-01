import AppKit
import SwiftUI

public final class OnboardingWindowController {
    private var window: NSWindow?
    private let settings: PasteSettings
    private let state = OnboardingStepState()

    public init(settings: PasteSettings = .shared) {
        self.settings = settings
    }

    public func show() {
        state.step = 0
        state.isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
        state.retentionSliderValue = settings.retention.sliderPosition

        if window == nil {
            let w = ClosableSettingsWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 440),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            w.title = "欢迎使用 PasteFlow"
            w.center()
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: OnboardingView(
                settings: settings,
                state: state,
                onFinish: { [weak self] in
                    self?.settings.hasCompletedOnboarding = true
                    self?.window?.close()
                }
            ))
            self.window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

final class OnboardingStepState: ObservableObject {
    @Published var step: Int = 0
    @Published var isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
    @Published var isDraggingRetention: Bool = false
    @Published var retentionSliderValue: Double = PasteSettings.shared.retention.sliderPosition
}

struct OnboardingView: View {
    @ObservedObject var settings: PasteSettings
    @ObservedObject var state: OnboardingStepState
    let onFinish: () -> Void

    private var retentionSliderBinding: Binding<Double> {
        let settingsRef = settings
        let stateRef = state
        return Binding<Double>(
            get: { stateRef.isDraggingRetention ? stateRef.retentionSliderValue : settingsRef.retention.sliderPosition },
            set: { newVal in
                stateRef.retentionSliderValue = newVal
                settingsRef.retention = HistoryRetention.fromSliderPosition(newVal)
            }
        )
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 4)

            Group {
                if state.step == 0 {
                    welcomeStep
                } else if state.step == 1 {
                    permissionsStep
                } else {
                    readyStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { idx in
                        Circle()
                            .fill(idx == state.step ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: 8, height: 8)
                    }
                }

                Spacer()

                if state.step > 0 {
                    Button("上一步") {
                        state.step -= 1
                    }
                }

                if state.step < 2 {
                    Button("继续") {
                        state.step += 1
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("开始使用") {
                        onFinish()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(24)
        .frame(width: 520, height: 440)
        .onAppear {
            state.retentionSliderValue = settings.retention.sliderPosition
            state.isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
        }
    }

    private var welcomeStep: some View {
        let settingsRef = settings
        let stateRef = state
        return VStack(spacing: 14) {
            Group {
                if let appIcon = NSApp.applicationIconImage {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 76, height: 76)
                } else {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.accentColor)
                        .frame(width: 72, height: 72)
                }
            }
            Text("一种更好的复制和粘贴方法")
                .font(.title2.bold())
            Text("PasteFlow 是您剪贴板的时间机器，自动记录文本、网页链接、图片（含 OCR 文字识别）、颜色与文件，让您瞬间找回曾经复制过的任何内容。")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)

            // Same 1:1 continuous Retention Slider synced with Settings
            VStack(alignment: .leading, spacing: 6) {
                Text("剪贴板历史记录保留时长")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)

                Slider(
                    value: retentionSliderBinding,
                    in: 0...1,
                    onEditingChanged: { editing in
                        DispatchQueue.main.async {
                            withAnimation(.easeInOut(duration: 0.14)) {
                                stateRef.isDraggingRetention = editing
                            }
                            if !editing {
                                stateRef.retentionSliderValue = settingsRef.retention.sliderPosition
                            }
                        }
                    }
                )

                HStack {
                    ForEach(0..<5, id: \.self) { i in
                        Rectangle()
                            .fill(Color.secondary.opacity(0.45))
                            .frame(width: 1, height: 4)
                        if i < 4 { Spacer() }
                    }
                }
                .padding(.horizontal, 7)

                ZStack {
                    HStack {
                        ForEach(Array(HistoryRetention.majorTickLabels.enumerated()), id: \.offset) { idx, label in
                            Text(label)
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                            if idx < HistoryRetention.majorTickLabels.count - 1 {
                                Spacer()
                            }
                        }
                    }
                    .opacity(state.isDraggingRetention ? 0 : 1)

                    Text(settings.retention.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.primary)
                        .opacity(state.isDraggingRetention ? 1 : 0)
                }
                .frame(height: 18)
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
        }
    }

    private var permissionsStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "hand.raised.circle.fill")
                .font(.system(size: 52))
                .foregroundColor(.orange)
            Text("粘贴到任何应用")
                .font(.title2.bold())
            Text("为了在选中卡片后直接粘贴到当前活动应用程序，请在系统设置中允许 PasteFlow 访问辅助功能。您也可以稍后在设置中启用。")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)

            HStack(spacing: 12) {
                if state.isAccessibilityTrusted {
                    Label("无障碍访问已启用", systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.headline)
                } else {
                    Button("启用无障碍访问…") {
                        ClipboardMonitor.requestAccessibilityPrompt()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            state.isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    Button("刷新状态") {
                        state.isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
                    }
                }
            }
            .padding(.top, 4)

            Toggle("登录时自动打开 PasteFlow", isOn: $settings.openAtLogin)
                .toggleStyle(.checkbox)
                .padding(.top, 6)
        }
    }

    private var readyStep: some View {
        let qpText = settings.quickPasteModifier == .none
            ? "已关闭快速粘贴"
            : "按 \(settings.quickPasteModifier.symbolPrefix ?? "⌘")1–9 快速粘贴"
        return VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 52))
                .foregroundColor(.green)
            Text("一切准备就绪")
                .font(.title2.bold())
            VStack(alignment: .leading, spacing: 8) {
                Label("按 \(settings.activatePasteShortcut?.displayString ?? "⇧⌘V") 随时呼出底部卡片架", systemImage: "keyboard")
                Label("按 \(settings.activatePasteStackShortcut?.displayString ?? "⇧⌘C") 打开 Paste Stack 队列", systemImage: "square.stack.3d.up")
                Label("\(qpText)，按空格键 QuickLook 预览", systemImage: "bolt.fill")
                Label("按住 \(settings.plainTextModifier.displayName) + Return 以纯文本粘贴", systemImage: "textformat")
            }
            .font(.subheadline)
            .padding(.top, 6)
        }
    }
}
