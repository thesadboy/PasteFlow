import AppKit
import Foundation
import SwiftUI

public enum ClipItemKind: String, Codable, CaseIterable, Identifiable {
    case text
    case link
    case image
    case color
    case files

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .text: return "文本"
        case .link: return "链接"
        case .image: return "图片"
        case .color: return "颜色"
        case .files: return "文件"
        }
    }

    public var systemImage: String {
        switch self {
        case .text: return "doc.text"
        case .link: return "link"
        case .image: return "photo"
        case .color: return "paintpalette"
        case .files: return "folder"
        }
    }

    public var accentHex: String {
        switch self {
        case .text: return "#4A90E2"
        case .link: return "#34C759"
        case .image: return "#AF52DE"
        case .color: return "#FF9500"
        case .files: return "#5856D6"
        }
    }
}

public struct ClipItem: Identifiable, Codable, Equatable {
    public let id: UUID
    public var kind: ClipItemKind
    public var title: String
    public var customTitle: String?
    public var textContent: String?
    public var rtfData: Data?
    public var htmlData: Data?
    public var rtfdData: Data?
    public var urlString: String?
    public var imageFileName: String?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var ocrText: String?
    public var linkTitle: String?
    public var linkIconFileName: String?
    public var linkPreviewImageFileName: String?
    public var filePaths: [String]?
    public var colorHex: String?
    public var sourceAppName: String
    public var sourceAppBundleID: String?
    public var createdAt: Date
    public var lastUsedAt: Date
    public var pinboardIDs: [UUID]
    public var contentHash: String

    public init(
        id: UUID = UUID(),
        kind: ClipItemKind,
        title: String,
        customTitle: String? = nil,
        textContent: String? = nil,
        rtfData: Data? = nil,
        htmlData: Data? = nil,
        rtfdData: Data? = nil,
        urlString: String? = nil,
        imageFileName: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        ocrText: String? = nil,
        linkTitle: String? = nil,
        linkIconFileName: String? = nil,
        linkPreviewImageFileName: String? = nil,
        filePaths: [String]? = nil,
        colorHex: String? = nil,
        sourceAppName: String,
        sourceAppBundleID: String? = nil,
        createdAt: Date = Date(),
        lastUsedAt: Date = Date(),
        pinboardIDs: [UUID] = [],
        contentHash: String
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.customTitle = customTitle
        self.textContent = textContent
        self.rtfData = rtfData
        self.htmlData = htmlData
        self.rtfdData = rtfdData
        self.urlString = urlString
        self.imageFileName = imageFileName
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.ocrText = ocrText
        self.linkTitle = linkTitle
        self.linkIconFileName = linkIconFileName
        self.linkPreviewImageFileName = linkPreviewImageFileName
        self.filePaths = filePaths
        self.colorHex = colorHex
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.pinboardIDs = pinboardIDs
        self.contentHash = contentHash
    }
}

public struct Pinboard: Identifiable, Codable, Equatable, Hashable {
    public let id: UUID
    public var name: String
    public var colorHex: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#007AFF",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.createdAt = createdAt
    }

    public static let paletteHexes: [String] = [
        "#007AFF", "#34C759", "#FF9500", "#FF3B30",
        "#AF52DE", "#FF2D55", "#5AC8FA", "#FFCC00"
    ]
}

public enum HistoryRetention: String, Codable, CaseIterable, Identifiable {
    case day = "day"
    case twoDays = "2days"
    case threeDays = "3days"
    case fourDays = "4days"
    case fiveDays = "5days"
    case sixDays = "6days"
    case week = "week"
    case twoWeeks = "2weeks"
    case threeWeeks = "3weeks"
    case month = "month"
    case twoMonths = "2months"
    case threeMonths = "3months"
    case fourMonths = "4months"
    case fiveMonths = "5months"
    case sixMonths = "6months"
    case sevenMonths = "7months"
    case eightMonths = "8months"
    case nineMonths = "9months"
    case tenMonths = "10months"
    case elevenMonths = "11months"
    case year = "year"
    case twoYears = "2years"
    case threeYears = "3years"
    case forever = "forever"

    public var id: String { rawValue }

    public static let majorTickLabels: [String] = ["天", "周", "个月", "年", "永久"]
    public static let majorPresets: [HistoryRetention] = [.day, .week, .month, .year, .forever]

    public var displayName: String {
        switch self {
        case .day: return "1 天"
        case .twoDays: return "2 天"
        case .threeDays: return "3 天"
        case .fourDays: return "4 天"
        case .fiveDays: return "5 天"
        case .sixDays: return "6 天"
        case .week: return "1 周"
        case .twoWeeks: return "2 周"
        case .threeWeeks: return "3 周"
        case .month: return "1 个月"
        case .twoMonths: return "2 个月"
        case .threeMonths: return "3 个月"
        case .fourMonths: return "4 个月"
        case .fiveMonths: return "5 个月"
        case .sixMonths: return "6 个月"
        case .sevenMonths: return "7 个月"
        case .eightMonths: return "8 个月"
        case .nineMonths: return "9 个月"
        case .tenMonths: return "10 个月"
        case .elevenMonths: return "11 个月"
        case .year: return "1 年"
        case .twoYears: return "2 年"
        case .threeYears: return "3 年"
        case .forever: return "无限"
        }
    }

    public var timeInterval: TimeInterval? {
        let d: TimeInterval = 24 * 60 * 60
        switch self {
        case .day: return 1 * d
        case .twoDays: return 2 * d
        case .threeDays: return 3 * d
        case .fourDays: return 4 * d
        case .fiveDays: return 5 * d
        case .sixDays: return 6 * d
        case .week: return 7 * d
        case .twoWeeks: return 14 * d
        case .threeWeeks: return 21 * d
        case .month: return 30 * d
        case .twoMonths: return 60 * d
        case .threeMonths: return 90 * d
        case .fourMonths: return 120 * d
        case .fiveMonths: return 150 * d
        case .sixMonths: return 180 * d
        case .sevenMonths: return 210 * d
        case .eightMonths: return 240 * d
        case .nineMonths: return 270 * d
        case .tenMonths: return 300 * d
        case .elevenMonths: return 330 * d
        case .year: return 365 * d
        case .twoYears: return 730 * d
        case .threeYears: return 1095 * d
        case .forever: return nil
        }
    }

    // Piecewise linear mapping so 天=0.0, 周=0.25, 个月=0.50, 年=0.75, 永久=1.0
    public var sliderPosition: Double {
        let seg1: [HistoryRetention] = [.day, .twoDays, .threeDays, .fourDays, .fiveDays, .sixDays]
        let seg2: [HistoryRetention] = [.week, .twoWeeks, .threeWeeks]
        let seg3: [HistoryRetention] = [.month, .twoMonths, .threeMonths, .fourMonths, .fiveMonths, .sixMonths, .sevenMonths, .eightMonths, .nineMonths, .tenMonths, .elevenMonths]
        let seg4: [HistoryRetention] = [.year, .twoYears, .threeYears, .forever]

        if let i = seg1.firstIndex(of: self) { return Double(i) / Double(seg1.count) * 0.25 }
        if let i = seg2.firstIndex(of: self) { return 0.25 + Double(i) / Double(seg2.count) * 0.25 }
        if let i = seg3.firstIndex(of: self) { return 0.50 + Double(i) / Double(seg3.count) * 0.25 }
        if let i = seg4.firstIndex(of: self) { return 0.75 + Double(i) / Double(seg4.count - 1) * 0.25 }
        return 0.5
    }

    public static func fromSliderPosition(_ value: Double) -> HistoryRetention {
        let v = min(max(value, 0.0), 1.0)
        if v >= 0.96 { return .forever }
        if v < 0.25 {
            let seg1: [HistoryRetention] = [.day, .twoDays, .threeDays, .fourDays, .fiveDays, .sixDays]
            let idx = min(Int((v / 0.25) * Double(seg1.count)), seg1.count - 1)
            return seg1[idx]
        } else if v < 0.50 {
            let seg2: [HistoryRetention] = [.week, .twoWeeks, .threeWeeks]
            let idx = min(Int(((v - 0.25) / 0.25) * Double(seg2.count)), seg2.count - 1)
            return seg2[idx]
        } else if v < 0.75 {
            let seg3: [HistoryRetention] = [.month, .twoMonths, .threeMonths, .fourMonths, .fiveMonths, .sixMonths, .sevenMonths, .eightMonths, .nineMonths, .tenMonths, .elevenMonths]
            let idx = min(Int(((v - 0.50) / 0.25) * Double(seg3.count)), seg3.count - 1)
            return seg3[idx]
        } else {
            let seg4: [HistoryRetention] = [.year, .twoYears, .threeYears, .forever]
            let idx = min(Int(round(((v - 0.75) / 0.25) * Double(seg4.count - 1))), seg4.count - 1)
            return seg4[idx]
        }
    }
}

public enum DateFilter: String, CaseIterable, Identifiable {
    case all
    case today
    case yesterday
    case last7Days
    case last30Days

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .all: return "全部日期"
        case .today: return "今天"
        case .yesterday: return "昨天"
        case .last7Days: return "最近 7 天"
        case .last30Days: return "最近 30 天"
        }
    }

    public func matches(_ date: Date, now: Date = Date()) -> Bool {
        let cal = Calendar.current
        switch self {
        case .all:
            return true
        case .today:
            return cal.isDateInToday(date)
        case .yesterday:
            return cal.isDateInYesterday(date)
        case .last7Days:
            guard let cutoff = cal.date(byAdding: .day, value: -7, to: now) else { return true }
            return date >= cutoff
        case .last30Days:
            guard let cutoff = cal.date(byAdding: .day, value: -30, to: now) else { return true }
            return date >= cutoff
        }
    }
}

public struct ParsedColor: Equatable {
    public let hex: String
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    public var swiftUIColor: Color {
        Color(nsColor: nsColor)
    }

    public var rgbString: String {
        let r = Int(round(red * 255))
        let g = Int(round(green * 255))
        let b = Int(round(blue * 255))
        if alpha < 0.999 {
            return String(format: "rgba(%d, %d, %d, %.2f)", r, g, b, alpha)
        }
        return "rgb(\(r), \(g), \(b))"
    }

    public var hslString: String {
        let maxC = max(red, green, blue)
        let minC = min(red, green, blue)
        let l = (maxC + minC) / 2.0
        var h = 0.0
        var s = 0.0
        if maxC != minC {
            let d = maxC - minC
            s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC)
            if maxC == red {
                h = (green - blue) / d + (green < blue ? 6.0 : 0.0)
            } else if maxC == green {
                h = (blue - red) / d + 2.0
            } else {
                h = (red - green) / d + 4.0
            }
            h /= 6.0
        }
        return String(format: "hsl(%d, %d%%, %d%%)", Int(round(h * 360)), Int(round(s * 100)), Int(round(l * 100)))
    }

    public var swiftUICodeString: String {
        String(format: "Color(red: %.2f, green: %.2f, blue: %.2f)", red, green, blue)
    }

    public var isLight: Bool {
        let luminance = 0.299 * red + 0.587 * green + 0.114 * blue
        return luminance > 0.62
    }
}

public enum ColorParser {
    public static func parse(_ raw: String) -> ParsedColor? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 48 else { return nil }

        if let hex = parseHex(trimmed) {
            return hex
        }
        if let rgb = parseRGB(trimmed) {
            return rgb
        }
        return nil
    }

    private static func parseHex(_ s: String) -> ParsedColor? {
        guard s.hasPrefix("#") else { return nil }
        let hexBody = String(s.dropFirst())
        guard hexBody.allSatisfy({ $0.isHexDigit }) else { return nil }

        let expanded: String
        switch hexBody.count {
        case 3:
            expanded = hexBody.map { "\($0)\($0)" }.joined() + "FF"
        case 6:
            expanded = hexBody + "FF"
        case 8:
            expanded = hexBody
        default:
            return nil
        }

        guard let value = UInt64(expanded, radix: 16) else { return nil }
        let r = Double((value >> 24) & 0xFF) / 255.0
        let g = Double((value >> 16) & 0xFF) / 255.0
        let b = Double((value >> 8) & 0xFF) / 255.0
        let a = Double(value & 0xFF) / 255.0

        let canonicalHex: String
        if hexBody.count == 8 {
            canonicalHex = "#" + expanded.uppercased()
        } else {
            canonicalHex = "#" + String(expanded.prefix(6)).uppercased()
        }
        return ParsedColor(hex: canonicalHex, red: r, green: g, blue: b, alpha: a)
    }

    private static func parseRGB(_ s: String) -> ParsedColor? {
        let lower = s.lowercased()
        guard (lower.hasPrefix("rgb(") || lower.hasPrefix("rgba(")), lower.hasSuffix(")") else {
            return nil
        }
        guard let openIdx = lower.firstIndex(of: "("),
              let closeIdx = lower.lastIndex(of: ")") else { return nil }
        let inner = lower[lower.index(after: openIdx)..<closeIdx]
        let parts = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3 || parts.count == 4 else { return nil }
        guard let rVal = Double(parts[0]),
              let gVal = Double(parts[1]),
              let bVal = Double(parts[2]),
              (0...255).contains(rVal),
              (0...255).contains(gVal),
              (0...255).contains(bVal) else { return nil }

        let aVal: Double
        if parts.count == 4 {
            guard let a = Double(parts[3]), (0...1).contains(a) else { return nil }
            aVal = a
        } else {
            aVal = 1.0
        }

        let r = rVal / 255.0
        let g = gVal / 255.0
        let b = bVal / 255.0
        let hex = String(format: "#%02X%02X%02X", Int(round(rVal)), Int(round(gVal)), Int(round(bVal)))
        return ParsedColor(hex: hex, red: r, green: g, blue: b, alpha: aVal)
    }
}

public extension Color {
    init(hex: String) {
        if let parsed = ColorParser.parse(hex) {
            self = parsed.swiftUIColor
        } else {
            self = .accentColor
        }
    }
}

public final class AppIconColorCache {
    public static let shared = AppIconColorCache()
    private var cache: [String: Color] = [:]

    public func dominantColor(forBundleID bundleID: String?, fallbackHex: String) -> Color {
        guard let bundleID, !bundleID.isEmpty else {
            return Color(hex: fallbackHex)
        }
        if let cached = cache[bundleID] {
            return cached
        }
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return Color(hex: fallbackHex)
        }
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        let extracted = Self.extractVibrantColor(from: icon) ?? Color(hex: fallbackHex)
        cache[bundleID] = extracted
        return extracted
    }

    private static func extractVibrantColor(from image: NSImage) -> Color? {
        let sampleSize = NSSize(width: 24, height: 24)
        let small = NSImage(size: sampleSize)
        small.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: sampleSize))
        small.unlockFocus()

        guard let tiff = small.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else {
            return nil
        }

        var bestR = 0.0, bestG = 0.0, bestB = 0.0
        var totalWeight = 0.0

        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let a = Double(c.alphaComponent)
                if a < 0.5 { continue }
                var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, al: CGFloat = 0
                c.getHue(&h, saturation: &s, brightness: &b, alpha: &al)
                // Prefer vibrant, readable header colors (skip near-white/near-black/grey)
                if s < 0.22 || b < 0.2 || b > 0.96 { continue }
                let weight = Double(s * s) * Double(b) * a
                bestR += Double(c.redComponent) * weight
                bestG += Double(c.greenComponent) * weight
                bestB += Double(c.blueComponent) * weight
                totalWeight += weight
            }
        }

        guard totalWeight > 0.1 else { return nil }
        let r = min(max(bestR / totalWeight, 0.0), 1.0)
        let g = min(max(bestG / totalWeight, 0.0), 1.0)
        let b = min(max(bestB / totalWeight, 0.0), 1.0)
        // Slightly deepen overly bright colors so white header text stays crisp
        let lum = 0.299 * r + 0.587 * g + 0.114 * b
        let factor = lum > 0.72 ? (0.68 / lum) : 1.0
        return Color(nsColor: NSColor(srgbRed: r * factor, green: g * factor, blue: b * factor, alpha: 1.0))
    }
}

public struct ShortcutBinding: Codable, Equatable {
    public var keyCode: UInt32
    public var modifiers: UInt32 // Carbon modifiers (cmdKey, shiftKey, optionKey, controlKey)

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Carbon: cmdKey=256, shiftKey=512, optionKey=2048, controlKey=4096
    public static let defaultActivatePaste = ShortcutBinding(keyCode: 9, modifiers: 256 | 512) // ⇧⌘V
    public static let defaultActivatePasteStack = ShortcutBinding(keyCode: 8, modifiers: 256 | 512) // ⇧⌘C
    public static let defaultNextPinboard = ShortcutBinding(keyCode: 124, modifiers: 256) // ⌘→
    public static let defaultPreviousPinboard = ShortcutBinding(keyCode: 123, modifiers: 256) // ⌘←

    public var displayString: String {
        var parts: [String] = []
        if (modifiers & 4096) != 0 { parts.append("⌃") }
        if (modifiers & 2048) != 0 { parts.append("⌥") }
        if (modifiers & 512) != 0 { parts.append("⇧") }
        if (modifiers & 256) != 0 { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined()
    }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= 256 }
        if flags.contains(.shift) { m |= 512 }
        if flags.contains(.option) { m |= 2048 }
        if flags.contains(.control) { m |= 4096 }
        return m
    }

    public static func keyName(for keyCode: UInt32) -> String {
        let map: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L",
            38: "J", 40: "K", 45: "N", 46: "M", 49: "Space",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return map[keyCode] ?? "Key(\(keyCode))"
    }
}

public enum QuickPasteModifier: String, Codable, CaseIterable, Identifiable {
    case command
    case option
    case control
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .command: return "⌘ Command"
        case .option: return "⌥ Option"
        case .control: return "⌃ Control"
        case .none: return "无"
        }
    }

    public var symbolPrefix: String? {
        switch self {
        case .command: return "⌘"
        case .option: return "⌥"
        case .control: return "⌃"
        case .none: return nil
        }
    }

    public var eventFlag: NSEvent.ModifierFlags? {
        switch self {
        case .command: return .command
        case .option: return .option
        case .control: return .control
        case .none: return nil
        }
    }
}

public enum PlainTextModifier: String, Codable, CaseIterable, Identifiable {
    case shift
    case option
    case control
    case command
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .shift: return "⇧ Shift"
        case .option: return "⌥ Option"
        case .control: return "⌃ Control"
        case .command: return "⌘ Command"
        case .none: return "无"
        }
    }

    public var eventFlag: NSEvent.ModifierFlags? {
        switch self {
        case .shift: return .shift
        case .option: return .option
        case .control: return .control
        case .command: return .command
        case .none: return nil
        }
    }
}
