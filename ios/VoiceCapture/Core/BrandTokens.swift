import SwiftUI

// Design tokens for the app (colors, radii).
// Single source of truth: brand/tokens.json + docs/BRAND_VI.md
// App code references Brand.xxx only; no raw hex values.

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r = Double((v & 0xFF0000) >> 16) / 255.0
        let g = Double((v & 0x00FF00) >> 8) / 255.0
        let b = Double(v & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

enum Brand {
    // Brand colors
    static let brand = Color(hex: "#ff3b30")
    static let brandStrong = Color(hex: "#d70015")
    static let brandSoft = Color(hex: "#ff3b30").opacity(0.08)
    // Secondary accent
    static let primary = Color(hex: "#5b21b6")
    // Semantic colors
    static let green = Color(hex: "#16a34a")
    static let orange = Color(hex: "#f59e0b")
    static let red = Color(hex: "#ef4444")
    static let blue = Color(hex: "#2563eb")
    // Neutrals
    static let muted = Color(hex: "#94a3b8")

    // Brand gradient (135°, red -> dark red)
    static let gradient = LinearGradient(
        colors: [brand, brandStrong],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// Standard waveform mark (red gradient rounded square + 7 symmetric white bars). `size` is the square side length.
struct BrandLogo: View {
    var size: CGFloat = 64
    private let heights: [CGFloat] = [0.30, 0.52, 0.74, 0.95, 0.74, 0.52, 0.30]

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(Brand.gradient)
            .frame(width: size, height: size)
            .overlay(
                HStack(spacing: size * 0.047) {
                    ForEach(heights.indices, id: \.self) { i in
                        Capsule()
                            .fill(.white)
                            .frame(width: size * 0.074, height: size * 0.46 * heights[i])
                    }
                }
            )
            .shadow(color: Brand.brand.opacity(0.3), radius: size * 0.09, y: 2)
    }
}
