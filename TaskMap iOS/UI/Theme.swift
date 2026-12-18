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

private struct CardModifier: ViewModifier {
    let palette: Palette

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            }
    }
}

extension View {
    func card(_ palette: Palette) -> some View {
        modifier(CardModifier(palette: palette))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    let palette: Palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.vazir(size: 14, weight: .medium))
            .foregroundStyle(palette.fg)
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(configuration.isPressed ? palette.secondaryHover : palette.secondary)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    let palette: Palette
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.vazir(size: 14, weight: .semiBold))
            .foregroundStyle(palette.onPrimary)
            .padding(.horizontal, 14)
            .frame(minWidth: 44, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(configuration.isPressed ? palette.primaryHover : palette.primary)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
