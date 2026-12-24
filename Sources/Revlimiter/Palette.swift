import SwiftUI
import UsageCore

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension ProviderID {
    var dotColor: Color {
        switch self {
        case .claude: Color(hex: 0xD97757)
        case .codex: Color(hex: 0x3FB98A)
        case .antigravity: Color(hex: 0x7B83EB)
        }
    }
}

extension InsightsSource {
    var dotColor: Color {
        switch self {
        case .claude: Color(hex: 0xD97757)
        case .codex: ProviderID.codex.dotColor
        case .gemini: ProviderID.antigravity.dotColor
        }
    }
}

extension Severity {
    /// `normal` is nil so callers can fall back to the primary text color.
    var tint: Color? {
        switch self {
        case .normal: nil
        case .warning: Color(hex: 0xE5A50A)
        case .critical: Color(hex: 0xE5484D)
        }
    }
}
