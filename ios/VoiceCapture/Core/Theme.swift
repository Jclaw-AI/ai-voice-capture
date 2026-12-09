import SwiftUI

// Semantic alias layer over Brand tokens (see BrandTokens.swift / brand/tokens.json).
// Views use Theme.* / Brand.*; no raw hex values.
enum Theme {
    static let primary = Brand.brand
    static let primaryDark = Brand.brandStrong
    static let accent = Brand.brandStrong

    static let gradient = Brand.gradient

    static let cardBg = Color(.secondarySystemGroupedBackground)
    static let bg = Color(.systemGroupedBackground)
}

extension Color {
    static func statusColor(_ status: String) -> Color {
        switch status {
        case "uploaded": return Brand.blue
        case "transcribing": return Brand.orange
        case "transcribed": return Brand.blue
        case "analyzing": return Brand.primary
        case "done": return Brand.green
        case "error": return Brand.red
        case "no_speech": return Brand.muted
        case "local": return Brand.muted
        default: return Brand.muted
        }
    }
}

@MainActor
func statusLabel(_ status: String) -> String {
    switch status {
    case "uploaded", "transcribing", "transcribed", "analyzing", "done", "error", "local", "no_speech":
        return L("status.\(status)")
    default: return status
    }
}
