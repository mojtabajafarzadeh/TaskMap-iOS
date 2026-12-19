import Foundation
import SwiftUI

struct Palette {
    let canvas: Color
    let surface: Color
    let input: Color
    let track: Color
    let border: Color
    let borderMuted: Color
    let fg: Color
    let fgMuted: Color
    let accent: Color
    let primary: Color
    let primaryHover: Color
    let onPrimary: Color
    let secondary: Color
    let secondaryHover: Color
    let danger: Color
    let dangerMuted: Color
    let overlay: Color
    let heat0: Color
    let heat1: Color
    let heat2: Color
    let heat3: Color
    let heat4: Color

    var accentMuted: Color {
        accent.opacity(0.15)
    }

    static let dark = Palette(
        canvas: Color(hex: "#0d1117"),
        surface: Color(hex: "#161b22"),
        input: Color(hex: "#0d1117"),
        track: Color(hex: "#21262d"),
        border: Color(hex: "#30363d"),
        borderMuted: Color(hex: "#21262d"),
        fg: Color(hex: "#e6edf3"),
        fgMuted: Color(hex: "#7d8590"),
        accent: Color(hex: "#2f81f7"),
        primary: Color(hex: "#238636"),
        primaryHover: Color(hex: "#2ea043"),
        onPrimary: Color(hex: "#ffffff"),
        secondary: Color(hex: "#21262d"),
        secondaryHover: Color(hex: "#30363d"),
        danger: Color(hex: "#f85149"),
        dangerMuted: Color(hex: "#f8514926"),
        overlay: Color(hex: "#010409b3"),
        heat0: Color(hex: "#0d1117"),
        heat1: Color(hex: "#0e4429"),
        heat2: Color(hex: "#006d32"),
        heat3: Color(hex: "#26a641"),
        heat4: Color(hex: "#39d353")
    )

    static let light = Palette(
        canvas: Color(hex: "#ffffff"),
        surface: Color(hex: "#f6f8fa"),
        input: Color(hex: "#ffffff"),
        track: Color(hex: "#eaeef2"),
        border: Color(hex: "#d0d7de"),
        borderMuted: Color(hex: "#d8dee4"),
        fg: Color(hex: "#1f2328"),
        fgMuted: Color(hex: "#656d76"),
        accent: Color(hex: "#0969da"),
        primary: Color(hex: "#1f883d"),
        primaryHover: Color(hex: "#1a7f37"),
        onPrimary: Color(hex: "#ffffff"),
        secondary: Color(hex: "#f6f8fa"),
        secondaryHover: Color(hex: "#f3f4f6"),
        danger: Color(hex: "#d1242f"),
        dangerMuted: Color(hex: "#ffebe9"),
        overlay: Color(hex: "#1f232880"),
        heat0: Color(hex: "#ebedf0"),
        heat1: Color(hex: "#9be9a8"),
        heat2: Color(hex: "#40c463"),
        heat3: Color(hex: "#30a14e"),
        heat4: Color(hex: "#216e39")
    )
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue: Palette = .dark
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var raw: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&raw)
        let red, green, blue, alpha: Double
        if cleaned.count == 8 {
            red = Double((raw >> 24) & 0xFF) / 255
            green = Double((raw >> 16) & 0xFF) / 255
            blue = Double((raw >> 8) & 0xFF) / 255
            alpha = Double(raw & 0xFF) / 255
        } else {
            red = Double((raw >> 16) & 0xFF) / 255
            green = Double((raw >> 8) & 0xFF) / 255
            blue = Double(raw & 0xFF) / 255
            alpha = 1
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

// MARK: - Ambient backdrop

/// A quiet, mesh-lit backdrop that gives the Liquid Glass layers something to refract.
/// It is static by design: no looping or full-screen motion.
struct AmbientBackground: View {
    @Environment(\.palette) private var palette

    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                SIMD2<Float>(0, 0), SIMD2<Float>(0.5, 0), SIMD2<Float>(1, 0),
                SIMD2<Float>(0, 0.5), SIMD2<Float>(0.5, 0.5), SIMD2<Float>(1, 0.5),
                SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1)
            ],
            colors: [
                palette.canvas, palette.canvas, palette.fg.opacity(0.07),
                palette.canvas, palette.canvas, palette.canvas,
                palette.fg.opacity(0.05), palette.canvas, palette.canvas
            ]
        )
        .ignoresSafeArea()
    }
}

// MARK: - Liquid Glass surfaces and controls

extension View {
    /// A colorless Liquid Glass surface for structural content groups.
    func glassPanel(_ palette: Palette, cornerRadius: CGFloat = 28) -> some View {
        glassEffect(
            .regular,
            in: .rect(cornerRadius: cornerRadius)
        )
    }

    /// A colorless interactive Liquid Glass well for text input.
    func glassField(_ palette: Palette, cornerRadius: CGFloat = 18) -> some View {
        glassEffect(
            .regular.interactive(),
            in: .rect(cornerRadius: cornerRadius)
        )
    }

    /// A flat, opaque content tile for rows inside a glass panel.
    func tile(_ palette: Palette, cornerRadius: CGFloat = 20) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(palette.surface)
        )
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(palette.borderMuted, lineWidth: 1)
        }
    }

    /// Guarantees a 44pt minimum hit target around compact glass buttons.
    func tapTarget(minHeight: CGFloat = 44) -> some View {
        frame(minHeight: minHeight)
            .contentShape(Rectangle())
    }
}

/// Touch-down is instant (no tween); release springs back from the live value.
struct PressableScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(
                configuration.isPressed ? nil : .spring(response: 0.3, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}

/// A colorless Liquid Glass pill for text buttons, with clear label contrast.
struct GlassPillButtonStyle: ButtonStyle {
    let palette: Palette
    var isEnabled: Bool = true
    var weight: VazirWeight = .medium
    var horizontalPadding: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.vazir(size: 14, weight: weight))
            .foregroundStyle(isEnabled ? palette.fg : palette.fgMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, horizontalPadding)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .glassEffect(.regular.interactive(), in: Capsule())
            .opacity(isEnabled ? 1 : 0.6)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(
                configuration.isPressed ? nil : .spring(response: 0.3, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}

/// A colorless Liquid Glass circle for compact icon-only buttons.
struct GlassIconButtonStyle: ButtonStyle {
    let palette: Palette
    var size: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(palette.fg)
            .frame(width: size, height: size)
            .contentShape(Circle())
            .glassEffect(.regular.interactive(), in: Circle())
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(
                configuration.isPressed ? nil : .spring(response: 0.3, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}
