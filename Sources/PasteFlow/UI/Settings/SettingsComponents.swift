import AppKit
import SwiftUI

// MARK: - Paste Settings Reusable Components
struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct PasteSettingsCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.09), lineWidth: 0.8)
        )
    }
}

struct PasteCardDivider: View {
    var body: some View {
        Divider()
            .opacity(0.45)
            .padding(.horizontal, 14)
    }
}

struct PasteToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

struct PasteRadioOptionRow: View {
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.14))
                        .frame(width: 15, height: 15)
                    if isSelected {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 6, height: 6)
                    }
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13))
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PasteShortcutRow: View {
    let title: String
    @Binding var binding: ShortcutBinding?

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
            Spacer()
            ShortcutRecorderControl(binding: $binding)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

final class ShortcutRecorderState: ObservableObject {
    @Published var isRecording: Bool = false
}

struct ShortcutRecorderControl: View {
    @Binding var binding: ShortcutBinding?
    @ObservedObject private var state = ShortcutRecorderState()

    var body: some View {
        ZStack {
            Button {
                if !state.isRecording {
                    startRecording()
                }
            } label: {
                Text(state.isRecording ? "按下快捷键" : (binding?.displayString ?? "无"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(state.isRecording ? .accentColor : (binding == nil ? .secondary : .primary))
                    .frame(width: 146, height: 24)
                    .background(
                        state.isRecording
                            ? Color.accentColor.opacity(0.22)
                            : Color.primary.opacity(0.14)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(state.isRecording ? Color.accentColor : Color.clear, lineWidth: 1.2)
                    )
            }
            .buttonStyle(.plain)

            if !state.isRecording && binding != nil {
                HStack {
                    Spacer()
                    Button {
                        binding = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 4)
                }
                .frame(width: 146, height: 24)
            }
        }
    }

    private func startRecording() {
        state.isRecording = true
        var monitor: Any?
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if event.keyCode == 53 && flags.isEmpty {
                state.isRecording = false
                if let monitor { NSEvent.removeMonitor(monitor) }
                return nil
            }
            let carbonMods = ShortcutBinding.carbonModifiers(from: flags)
            if (carbonMods & (256 | 4096)) != 0 {
                binding = ShortcutBinding(keyCode: UInt32(event.keyCode), modifiers: carbonMods)
                state.isRecording = false
                if let monitor { NSEvent.removeMonitor(monitor) }
                return nil
            }
            return nil
        }
    }
}
