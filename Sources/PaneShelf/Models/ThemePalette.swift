import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum RowDensity: String, CaseIterable, Identifiable {
    case compact
    case comfortable

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .compact: return "Compact"
        case .comfortable: return "Comfortable"
        }
    }

    var verticalPadding: CGFloat {
        switch self {
        case .compact: return 5
        case .comfortable: return 8
        }
    }

    var iconSize: CGFloat {
        switch self {
        case .compact: return 20
        case .comfortable: return 24
        }
    }
}

struct AccentPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let hex: String

    var color: Color { Color(hex: hex) }

    static let all: [AccentPreset] = [
        AccentPreset(id: "cobalt", name: "Cobalt", hex: "#4F7DF3"),
        AccentPreset(id: "indigo", name: "Indigo", hex: "#6366F1"),
        AccentPreset(id: "violet", name: "Violet", hex: "#8B5CF6"),
        AccentPreset(id: "fuchsia", name: "Fuchsia", hex: "#D946EF"),
        AccentPreset(id: "rose", name: "Rose", hex: "#F43F5E"),
        AccentPreset(id: "coral", name: "Coral", hex: "#F97316"),
        AccentPreset(id: "amber", name: "Amber", hex: "#F59E0B"),
        AccentPreset(id: "emerald", name: "Emerald", hex: "#10B981"),
        AccentPreset(id: "teal", name: "Teal", hex: "#14B8A6"),
        AccentPreset(id: "sky", name: "Sky", hex: "#0EA5E9"),
        AccentPreset(id: "slate", name: "Slate", hex: "#64748B"),
        AccentPreset(id: "graphite", name: "Graphite", hex: "#71717A")
    ]

    static func preset(for id: String) -> AccentPreset {
        all.first { $0.id == id } ?? all[0]
    }
}

struct ShelfIconOption: Identifiable, Equatable {
    let symbolName: String
    let label: String

    var id: String { symbolName }

    static let all: [ShelfIconOption] = [
        ShelfIconOption(symbolName: "tray.full.fill", label: "Tray"),
        ShelfIconOption(symbolName: "laptopcomputer", label: "Work"),
        ShelfIconOption(symbolName: "book.fill", label: "Reference"),
        ShelfIconOption(symbolName: "bubble.left.and.bubble.right.fill", label: "Comms"),
        ShelfIconOption(symbolName: "hammer.fill", label: "Build"),
        ShelfIconOption(symbolName: "paintbrush.fill", label: "Design"),
        ShelfIconOption(symbolName: "doc.text.fill", label: "Docs"),
        ShelfIconOption(symbolName: "terminal.fill", label: "Terminal"),
        ShelfIconOption(symbolName: "globe", label: "Web"),
        ShelfIconOption(symbolName: "chart.bar.fill", label: "Metrics"),
        ShelfIconOption(symbolName: "music.note", label: "Media"),
        ShelfIconOption(symbolName: "star.fill", label: "Priority")
    ]
}

extension Color {
    init(hex: String) {
        let cleaned = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        guard cleaned.count == 6, Scanner(string: cleaned).scanHexInt64(&value) else {
            self = .accentColor
            return
        }
        let r = Double((value & 0xFF0000) >> 16) / 255.0
        let g = Double((value & 0x00FF00) >> 8) / 255.0
        let b = Double(value & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
