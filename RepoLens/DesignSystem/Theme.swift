import SwiftUI
import UIKit

enum LensTheme {
    static let void = Color(hex: 0x05060A)
    static let surface = Color(hex: 0x0E1118)
    static let elevated = Color(hex: 0x161B26)
    static let stroke = Color(hex: 0x2A3344)
    static let cyan = Color(hex: 0x4DE8FF)
    static let magenta = Color(hex: 0xFF4DA6)
    static let gold = Color(hex: 0xFFB000)
    static let mint = Color(hex: 0x27E89A)
    static let violet = Color(hex: 0xA371F7)
    static let coral = Color(hex: 0xFF7A59)
    static let ice = Color(hex: 0x58A6FF)
    static let lime = Color(hex: 0xB8F566)
    static let ink = Color.white
    static let muted = Color.white.opacity(0.62)

    static let communityPalette: [Color] = [
        cyan, magenta, gold, mint, violet, coral, ice, lime,
        Color(hex: 0x4DD0E1), Color(hex: 0xD2A8FF), Color(hex: 0xF778BA), Color(hex: 0x7EE787)
    ]

    static func languageColor(_ language: String?) -> Color {
        switch language?.lowercased() {
        case "swift": ice
        case "typescript", "tsx": cyan
        case "javascript", "jsx": gold
        case "python": Color(hex: 0x3572A5)
        case "go": Color(hex: 0x00ADD8)
        case "rust": coral
        case "java": Color(hex: 0xB07219)
        case "kotlin": violet
        case "csharp", "c#": Color(hex: 0x178600)
        case "c": Color(hex: 0x555555)
        case "cpp", "c++": ice
        case "ruby": magenta
        case "php": Color(hex: 0x4F5D95)
        case "html": coral
        case "css", "scss": violet
        case "json": gold
        case "yaml", "yml": mint
        case "markdown", "md": Color(hex: 0x83A598)
        case "sql": cyan
        case "shell", "bash", "zsh": lime
        case "graphql": magenta
        case "protobuf": mint
        case "terraform": violet
        default: Color(hex: 0x8B949E)
        }
    }

    static func communityColor(_ id: Int) -> Color {
        communityPalette[abs(id) % communityPalette.count]
    }

    static func kindColor(_ kind: NodeKind) -> Color {
        switch kind {
        case .repository: gold
        case .package: violet
        case .file: ice
        case .function, .method: cyan
        case .structType, .classType, .enumType: magenta
        case .protocolType, .trait: mint
        case .endpoint: coral
        case .constant, .variable, .field: gold
        case .heading: Color(hex: 0x83A598)
        case .external: Color(hex: 0x6E7681)
        case .unknown: Color(hex: 0x8B949E)
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    var simd: SIMD3<Float> {
        let ui = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return SIMD3(Float(r), Float(g), Float(b))
    }
}
