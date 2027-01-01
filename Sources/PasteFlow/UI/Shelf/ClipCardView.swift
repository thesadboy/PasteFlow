import AppKit
import QuartzCore
import SwiftUI

struct ActiveFilterToken: View {
    let title: String
    let color: Color
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(0.2))
        .foregroundColor(color)
        .clipShape(Capsule())
    }
}

struct PinboardTab: View {
    let name: String
    let colorHex: String?
    let isSelected: Bool
    let isDropTargeted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let colorHex {
                    Circle()
                        .fill(Color(hex: colorHex))
                        .frame(width: 8, height: 8)
                } else {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 11))
                }
                Text(name)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                isDropTargeted
                    ? Color.accentColor.opacity(0.32)
                    : (isSelected ? Color.primary.opacity(0.15) : Color.clear)
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Paste Signature Card Design
struct ClipCardView: View {
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    var isMultiSelecting: Bool = false
    var isShelfVisible: Bool = true
    var selectionChangedAt: Date = .distantPast
    var quickPastePrefix: String? = "⌘"
    let storage: StorageService

    private var headerColor: Color {
        if item.kind == .color, let hex = item.colorHex {
            return Color(hex: hex)
        }
        if item.sourceAppBundleID == ClipboardMonitor.universalClipboardBundleID {
            return Color(hex: "#007AFF")
        }
        return AppIconColorCache.shared.dominantColor(
            forBundleID: item.sourceAppBundleID,
            fallbackHex: item.kind.accentHex
        )
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                // Header Banner (Paste Signature Dominant Color)
                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            if isMultiSelecting {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 13))
                                    .foregroundColor(.white)
                            }
                            Text(cardHeaderTitle)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            if !item.pinboardIDs.isEmpty {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 9))
                                    .foregroundColor(.white.opacity(0.9))
                            }
                        }
                        Text(relativeTimeString(item.lastUsedAt))
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.82))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 42)
                }
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(headerColor)

                // Body (Dark translucent glass card body matching Paste)
                cardBody
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, item.kind == .color ? 0 : (item.kind == .image ? 8 : 14))
                    .padding(.top, item.kind == .color ? 0 : (item.kind == .image ? 8 : 12))
                    .padding(.bottom, item.kind == .color ? 0 : 6)
                    .background(Color.black.opacity(0.42))

                // Footer (Centered clean metadata like Paste)
                if item.kind != .color {
                    cardFooter
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.42))
                }
            }

            // Source App Icon tucked cleanly into the right side of the header banner
            floatingAppIcon
                .padding(.top, 6)
                .padding(.trailing, 10)
        }
        .frame(width: 244, height: 242)
        .overlay(
            Group {
                if isSelected {
                    CardSpecularSheenView(
                        startDate: selectionChangedAt,
                        isPaused: !isShelfVisible
                    )
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .compositingGroup()
        .background(
            Group {
                if isSelected {
                    SelectedCardBreathingGlowView(isPaused: !isShelfVisible)
                }
            }
        )
        .shadow(
            color: Color.black.opacity(isSelected ? 0.44 : 0.28),
            radius: isSelected ? 8 : 6,
            y: isSelected ? 4 : 3
        )
        .overlay(
            Group {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.48, green: 0.82, blue: 1.0),
                                    Color.accentColor,
                                    Color(red: 0.10, green: 0.52, blue: 1.0)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2.4
                        )
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
                }
            }
        )
        .scaleEffect(isSelected ? 1.012 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isSelected)
    }

    @ViewBuilder
    private var floatingAppIcon: some View {
        if item.sourceAppBundleID == ClipboardMonitor.universalClipboardBundleID {
            Image(systemName: "iphone.and.arrow.forward")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.22))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .shadow(color: Color.black.opacity(0.18), radius: 2.5, y: 1)
        } else if let bundleID = item.sourceAppBundleID,
                  let icon = IconLookupCache.shared.appIcon(forBundleID: bundleID) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 40, height: 40)
                .shadow(color: Color.black.opacity(0.22), radius: 3, y: 1.5)
        } else {
            Image(systemName: item.kind.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white.opacity(0.95))
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    @ViewBuilder
    private var cardBody: some View {
        switch item.kind {
        case .text:
            if let rtf = storage.loadRTF(for: item),
               let nsAttr = NSAttributedString(rtf: rtf, documentAttributes: nil),
               let swiftAttr = try? AttributedString(nsAttr, including: \.appKit) {
                Text(swiftAttr)
                    .lineLimit(7)
                    .multilineTextAlignment(.leading)
            } else {
                Text(item.textContent ?? item.title)
                    .font(.system(size: 12.5))
                    .foregroundColor(.primary)
                    .lineLimit(7)
                    .multilineTextAlignment(.leading)
            }

        case .link:
            VStack(alignment: .leading, spacing: 6) {
                if let previewName = item.linkPreviewImageFileName {
                    AsyncCardImage(
                        url: storage.imageURL(for: previewName),
                        cacheKey: previewName,
                        maxPixelSize: 480,
                        contentMode: .fill
                    )
                    .frame(height: 68)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                HStack(spacing: 6) {
                    if let iconName = item.linkIconFileName {
                        AsyncCardImage(
                            url: storage.imageURL(for: iconName),
                            cacheKey: iconName,
                            maxPixelSize: 64,
                            contentMode: .fit
                        )
                        .frame(width: 16, height: 16)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    } else {
                        Image(systemName: "globe")
                            .font(.subheadline)
                            .foregroundColor(.green)
                    }
                    Text(item.linkTitle ?? URL(string: item.urlString ?? "")?.host ?? "链接")
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(2)
                }
                Text(item.urlString ?? "")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(item.linkPreviewImageFileName == nil ? 4 : 2)
            }

        case .image:
            if let fileName = item.imageFileName {
                ZStack(alignment: .bottomTrailing) {
                    AsyncCardImage(
                        url: storage.imageURL(for: fileName),
                        cacheKey: fileName,
                        maxPixelSize: 520,
                        contentMode: .fit
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    if item.ocrText != nil {
                        Text("OCR")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.65))
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .padding(4)
                    }
                }
            } else {
                Label("预览不可用", systemImage: "photo")
                    .foregroundColor(.secondary)
            }

        case .color:
            if let parsed = ColorParser.parse(item.colorHex ?? item.textContent ?? "") {
                ColorCardBody(parsed: parsed)
            } else {
                Text(item.textContent ?? "")
            }

        case .files:
            let paths = item.filePaths ?? []
            VStack {
                Spacer(minLength: 4)
                if let first = paths.first {
                    Image(nsImage: IconLookupCache.shared.fileIcon(forPath: first))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 118, height: 118)
                } else {
                    Image(systemName: "doc")
                        .font(.system(size: 56))
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var cardFooter: some View {
        HStack {
            Spacer()
            switch item.kind {
            case .text:
                let count = item.textContent?.count ?? 0
                Text("\(count) 个字符")
            case .link:
                Text(URL(string: item.urlString ?? "")?.host ?? "网页链接")
                    .lineLimit(1)
            case .image:
                if let w = item.imageWidth, let h = item.imageHeight {
                    Text("\(w) × \(h)")
                } else {
                    Text("图片")
                }
            case .color:
                Text(item.colorHex ?? "颜色")
            case .files:
                if let first = item.filePaths?.first {
                    Text(first)
                        .lineLimit(1)
                        .truncationMode(.head)
                } else {
                    let c = item.filePaths?.count ?? 0
                    Text("\(c) 个文件")
                }
            }
            Spacer()
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
    }

    private var cardHeaderTitle: String {
        if let custom = item.customTitle, !custom.isEmpty {
            return custom
        }
        if item.kind == .files {
            let count = item.filePaths?.count ?? 1
            return "\(count) 个文件"
        }
        return item.kind.displayName
    }

    private static let relativeDateFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    private func relativeTimeString(_ date: Date) -> String {
        Self.relativeDateFormatter.localizedString(for: date, relativeTo: Date())
    }
}

final class IconLookupCache {
    static let shared = IconLookupCache()
    private let appIcons = NSCache<NSString, NSImage>()
    private let fileIcons = NSCache<NSString, NSImage>()
    private var missingBundleIDs = Set<String>()

    private init() {
        appIcons.countLimit = 128
        fileIcons.countLimit = 128
    }

    func appIcon(forBundleID bundleID: String) -> NSImage? {
        if let cached = appIcons.object(forKey: bundleID as NSString) {
            return cached
        }
        if missingBundleIDs.contains(bundleID) {
            return nil
        }
        guard let rawURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            missingBundleIDs.insert(bundleID)
            return nil
        }
        let appURL = ClipboardMonitor.enclosingApplicationURL(for: rawURL) ?? rawURL
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        appIcons.setObject(icon, forKey: bundleID as NSString)
        return icon
    }

    func fileIcon(forPath path: String) -> NSImage {
        if let cached = fileIcons.object(forKey: path as NSString) {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: path)
        fileIcons.setObject(icon, forKey: path as NSString)
        return icon
    }
}


final class ColorCardState: ObservableObject {
    @Published var formatIndex: Int = 0
}

struct ColorCardBody: View {
    let parsed: ParsedColor
    @StateObject private var state = ColorCardState()

    private var formatLabel: (String, String) {
        switch state.formatIndex % 4 {
        case 0: return ("HEX", parsed.hex)
        case 1: return ("RGB", parsed.rgbString)
        case 2: return ("HSL", parsed.hslString)
        default: return ("SwiftUI", parsed.swiftUICodeString)
        }
    }

    var body: some View {
        ZStack {
            parsed.swiftUIColor
            VStack(spacing: 6) {
                Text(formatLabel.1)
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundColor(parsed.isLight ? .black : .white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                Text(formatLabel.0)
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background((parsed.isLight ? Color.black : Color.white).opacity(0.16))
                    .foregroundColor(parsed.isLight ? .black : .white)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            state.formatIndex = (state.formatIndex + 1) % 4
        }
        .help("点击切换颜色格式 (HEX / RGB / HSL / SwiftUI)")
    }
}

// MARK: - Native GPU Core Animation Specular Sheen (120Hz ProMotion smooth)
private struct CardSpecularSheenView: NSViewRepresentable {
    let startDate: Date
    let isPaused: Bool

    func makeNSView(context: Context) -> SpecularSheenNSView {
        let view = SpecularSheenNSView()
        view.triggerIfNeeded(startDate: startDate, isPaused: isPaused)
        return view
    }

    func updateNSView(_ nsView: SpecularSheenNSView, context: Context) {
        nsView.triggerIfNeeded(startDate: startDate, isPaused: isPaused)
    }
}

private final class SpecularSheenNSView: NSView {
    private let sheenLayer = CAGradientLayer()
    private var lastTriggerDate: Date = .distantPast

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous

        sheenLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        sheenLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        sheenLayer.colors = [
            NSColor.clear.cgColor,
            NSColor.white.withAlphaComponent(0.05).cgColor,
            NSColor.white.withAlphaComponent(0.22).cgColor,
            NSColor.white.withAlphaComponent(0.46).cgColor,
            NSColor.white.withAlphaComponent(0.18).cgColor,
            NSColor.white.withAlphaComponent(0.04).cgColor,
            NSColor.clear.cgColor
        ]
        sheenLayer.locations = [0.0, 0.22, 0.44, 0.50, 0.58, 0.78, 1.0]
        sheenLayer.bounds = CGRect(x: 0, y: 0, width: 124, height: 420)
        sheenLayer.position = CGPoint(x: -140, y: 121)
        sheenLayer.transform = CATransform3DMakeRotation(CGFloat(24.0 * .pi / 180.0), 0, 0, 1)
        sheenLayer.opacity = 0
        sheenLayer.compositingFilter = "screenBlendMode"
        layer?.addSublayer(sheenLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        sheenLayer.position.y = bounds.midY
    }

    func triggerIfNeeded(startDate: Date, isPaused: Bool) {
        if isPaused {
            sheenLayer.removeAllAnimations()
            sheenLayer.opacity = 0
            return
        }
        guard startDate != lastTriggerDate else { return }
        lastTriggerDate = startDate

        // Ignore stale timestamps older than 1.2s
        let age = Date().timeIntervalSince(startDate)
        guard age < 1.2 else { return }

        let delay = max(0, -age)
        let duration: CFTimeInterval = 1.08

        sheenLayer.removeAllAnimations()

        let moveAnim = CABasicAnimation(keyPath: "position.x")
        moveAnim.fromValue = -130.0
        moveAnim.toValue = 380.0
        moveAnim.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.78, 0.34, 1.0)

        let opacityAnim = CAKeyframeAnimation(keyPath: "opacity")
        opacityAnim.values = [0.0, 1.0, 1.0, 0.0]
        opacityAnim.keyTimes = [0.0, 0.14, 0.70, 1.0]

        let group = CAAnimationGroup()
        group.animations = [moveAnim, opacityAnim]
        group.duration = duration
        group.beginTime = CACurrentMediaTime() + delay
        group.fillMode = .backwards
        group.isRemovedOnCompletion = true

        sheenLayer.add(group, forKey: "specularSheen")
    }
}

// MARK: - Native GPU Core Animation Breathing Halo (120Hz ProMotion smooth, 0% CPU)
private struct SelectedCardBreathingGlowView: NSViewRepresentable {
    let isPaused: Bool

    func makeNSView(context: Context) -> BreathingGlowNSView {
        let view = BreathingGlowNSView()
        view.setPaused(isPaused)
        return view
    }

    func updateNSView(_ nsView: BreathingGlowNSView, context: Context) {
        nsView.setPaused(isPaused)
    }
}

private final class BreathingGlowNSView: NSView {
    private let glowLayer = CALayer()
    private var currentlyPaused: Bool = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false

        glowLayer.cornerRadius = 14
        glowLayer.cornerCurve = .continuous
        glowLayer.backgroundColor = NSColor.black.withAlphaComponent(0.01).cgColor
        glowLayer.shadowColor = NSColor.controlAccentColor.cgColor
        glowLayer.shadowOffset = .zero
        glowLayer.shadowRadius = 7.5
        glowLayer.shadowOpacity = 0.60
        layer?.addSublayer(glowLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glowLayer.frame = bounds
        glowLayer.shadowPath = CGPath(roundedRect: bounds, cornerWidth: 14, cornerHeight: 14, transform: nil)
        CATransaction.commit()
    }

    func setPaused(_ paused: Bool) {
        if paused {
            currentlyPaused = true
            glowLayer.removeAllAnimations()
            return
        }
        guard currentlyPaused || glowLayer.animation(forKey: "breatheHalo") == nil else { return }
        currentlyPaused = false

        let opacityAnim = CABasicAnimation(keyPath: "shadowOpacity")
        opacityAnim.fromValue = 0.45
        opacityAnim.toValue = 0.88

        let radiusAnim = CABasicAnimation(keyPath: "shadowRadius")
        radiusAnim.fromValue = 5.0
        radiusAnim.toValue = 8.5

        let group = CAAnimationGroup()
        group.animations = [opacityAnim, radiusAnim]
        group.duration = 1.8
        group.autoreverses = true
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        glowLayer.add(group, forKey: "breatheHalo")
    }
}

