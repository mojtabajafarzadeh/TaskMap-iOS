import SwiftUI

/// A segmented control whose selection is a single colorless Liquid Glass pill.
/// The pill follows the finger continuously while you press and drag across the
/// tabs — stretching like a liquid drop as it passes between them — then
/// springs into place on release.
///
/// The control lays its tabs out in a fixed left-to-right coordinate space and
/// reverses the visual order itself for right-to-left layouts, so touch
/// positions, the pill and the options always agree on which side is which.
struct GlassSegmentedPicker<Value: Equatable>: View {
    struct Option {
        let value: Value
        let title: String
    }

    let options: [Option]
    @Binding var selection: Value
    let palette: Palette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var containerWidth: CGFloat = 0
    @State private var dragX: CGFloat?

    private let spacing: CGFloat = 4
    private let height: CGFloat = 44
    private let spaceName = "glass-segmented-picker"

    // MARK: - Direction and order

    private var isRTL: Bool {
        layoutDirection == .rightToLeft
    }

    /// Options in physical left-to-right order.
    private var displayedOptions: [Option] {
        isRTL ? Array(options.reversed()) : options
    }

    private func logicalIndex(forPhysical index: Int) -> Int {
        isRTL ? options.count - 1 - index : index
    }

    private func physicalIndex(forLogical index: Int) -> Int {
        isRTL ? options.count - 1 - index : index
    }

    // MARK: - Geometry

    private var slotWidth: CGFloat {
        guard containerWidth > 0, !options.isEmpty else { return 0 }
        let gaps = spacing * CGFloat(max(options.count - 1, 0))
        return max(0, (containerWidth - gaps) / CGFloat(options.count))
    }

    private var step: CGFloat {
        slotWidth + spacing
    }

    private var firstCenter: CGFloat {
        slotWidth / 2
    }

    private var lastCenter: CGFloat {
        firstCenter + step * CGFloat(max(options.count - 1, 0))
    }

    private func center(forPhysicalSlot slot: Int) -> CGFloat {
        firstCenter + CGFloat(slot) * step
    }

    private var selectedPhysicalIndex: Int {
        let logical = options.firstIndex { $0.value == selection } ?? 0
        return physicalIndex(forLogical: logical)
    }

    // MARK: - Pill

    private var isDragging: Bool {
        dragX != nil
    }

    private var pillCenter: CGFloat {
        if let dragX { return dragX }
        return center(forPhysicalSlot: selectedPhysicalIndex)
    }

    /// 0 at a tab's center, 1 when the pill sits exactly between two tabs.
    private var stretchProgress: CGFloat {
        guard isDragging, slotWidth > 0 else { return 0 }
        let unit = (pillCenter - firstCenter) / max(step, 0.001)
        return min(abs(unit - unit.rounded()), 0.5) * 2
    }

    private var pillWidth: CGFloat {
        let stretch = reduceMotion ? 0 : 0.42
        return slotWidth * (1 + stretch * stretchProgress)
    }

    private var pillVerticalScale: CGFloat {
        let squash = reduceMotion ? 0 : 0.08
        return 1 - squash * stretchProgress
    }

    private var changeAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 0.78)
    }

    private var releaseAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.7)
    }

    private var labelAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.14)
    }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .topLeading) {
            if slotWidth > 0 {
                pill
            }
            HStack(spacing: spacing) {
                ForEach(Array(displayedOptions.enumerated()), id: \.offset) { pair in
                    segment(pair.element)
                }
            }
            .frame(height: height)
        }
        .frame(height: height)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            containerWidth = newWidth
        }
        .contentShape(Rectangle())
        .coordinateSpace(name: spaceName)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(spaceName))
                .onChanged { value in
                    track(value.location.x, translation: value.translation)
                }
                .onEnded { value in
                    track(value.location.x, translation: value.translation)
                    endDrag()
                }
        )
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }

    /// Sits in the layer under the tab labels so it can never cover them.
    private var pill: some View {
        Color.clear
            .frame(width: pillWidth, height: height)
            .glassEffect(.regular, in: Capsule())
            .scaleEffect(x: 1, y: pillVerticalScale, anchor: .center)
            .scaleEffect(isDragging ? 1.03 : 1, anchor: .center)
            .offset(x: pillCenter - pillWidth / 2)
            .allowsHitTesting(false)
    }

    private func segment(_ option: Option) -> some View {
        let isSelected = option.value == selection
        return Button {
            select(option.value)
        } label: {
            Text(option.title)
                .font(.vazir(size: 13, weight: isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? palette.fg : palette.fgMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: height)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
                .animation(labelAnimation, value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    // MARK: - Selection and drag

    private func select(_ value: Value) {
        guard value != selection else { return }
        withAnimation(changeAnimation) {
            selection = value
        }
    }

    private func track(_ x: CGFloat, translation: CGSize) {
        guard slotWidth > 0, !options.isEmpty else { return }
        if dragX == nil {
            // Engage only for a horizontal drag; vertical drags belong to the scroll view.
            guard abs(translation.width) > 4, abs(translation.width) > abs(translation.height) else { return }
        }
        let clamped = rubberBand(x)
        dragX = clamped
        let unit = (clamped - firstCenter) / max(step, 0.001)
        let slot = min(max(Int(unit.rounded()), 0), options.count - 1)
        let logical = logicalIndex(forPhysical: slot)
        let value = options[logical].value
        if value != selection {
            selection = value
        }
    }

    private func endDrag() {
        guard dragX != nil else { return }
        withAnimation(releaseAnimation) {
            dragX = nil
        }
    }

    private func rubberBand(_ x: CGFloat) -> CGFloat {
        if x < firstCenter { return firstCenter - (firstCenter - x) * 0.25 }
        if x > lastCenter { return lastCenter + (x - lastCenter) * 0.25 }
        return x
    }
}
