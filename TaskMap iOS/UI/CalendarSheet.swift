import SwiftUI

struct CalendarSheet: View {
    let onSelectDate: (String) -> Void

    @Environment(TaskStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var year: Int
    @State private var month: Int
    @State private var statsByDate: [String: DayStats] = [:]

    private static let weekdaySymbols = ["ش", "ی", "د", "س", "چ", "پ", "ج"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private struct CalendarCell: Identifiable {
        let key: String
        let day: Int

        var id: String { key }
    }

    init(onSelectDate: @escaping (String) -> Void) {
        self.onSelectDate = onSelectDate
        let parts = Dates.persianYearMonth(Dates.today) ?? (1404, 1)
        _year = State(initialValue: parts.year)
        _month = State(initialValue: parts.month)
    }

    private var cells: [CalendarCell?] {
        guard let info = Dates.persianMonthDays(year: year, month: month) else { return [] }
        let offset = Dates.weekdayIndex(info.first)
        var result: [CalendarCell?] = Array(repeating: nil, count: offset)
        for index in 0..<info.count {
            result.append(
                CalendarCell(key: Dates.addDays(info.first, index), day: index + 1)
            )
        }
        let remainder = result.count % 7
        if remainder != 0 {
            result.append(contentsOf: Array(repeating: nil, count: 7 - remainder))
        }
        return result
    }

    private var monthTitle: String {
        guard let info = Dates.persianMonthDays(year: year, month: month) else { return "" }
        return "\(Dates.formatMonth(info.first)) \(Dates.fa(year, grouping: false))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            topBar
            weekdayHeader
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(cells.enumerated()), id: \.offset) { pair in
                    if let cell = pair.element {
                        dayCell(cell)
                    } else {
                        Color.clear
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvas.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.canvas)
        .onAppear {
            if let parts = Dates.persianYearMonth(store.selected) {
                year = parts.year
                month = parts.month
            }
            reloadStats()
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button("بستن") {
                dismiss()
            }
            .buttonStyle(SecondaryButtonStyle(palette: palette))
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                }
                .buttonStyle(SecondaryButtonStyle(palette: palette))
                .accessibilityLabel("ماه قبل")
                Text(monthTitle)
                    .font(.vazir(size: 16, weight: .semiBold))
                    .foregroundStyle(palette.fg)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                }
                .buttonStyle(SecondaryButtonStyle(palette: palette))
                .accessibilityLabel("ماه بعد")
            }
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(Self.weekdaySymbols.enumerated()), id: \.offset) { pair in
                Text(pair.element)
                    .font(.vazir(size: 11, weight: .medium))
                    .foregroundStyle(palette.fgMuted)
                    .frame(maxWidth: .infinity, minHeight: 18)
            }
        }
    }

    private func dayCell(_ cell: CalendarCell) -> some View {
        let isToday = cell.key == store.today
        let isSelected = cell.key == store.selected
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

        return Button {
            onSelectDate(cell.key)
            dismiss()
        } label: {
            VStack(spacing: 3) {
                Text(Dates.fa(cell.day, grouping: false))
                    .font(.vazir(size: 14, weight: .medium))
                    .foregroundStyle(isSelected ? palette.accent : palette.fg)
                    .lineLimit(1)
                Circle()
                    .fill(dotColor(for: cell.key))
                    .frame(width: 6, height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                shape.fill(palette.surface)
            )
            .overlay {
                if isToday {
                    shape.strokeBorder(palette.accent, lineWidth: 1)
                }
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(palette.accent, lineWidth: 2)
                        .padding(-2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: cell.key))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    private func shiftMonth(by delta: Int) {
        let shifted = Dates.shiftPersianMonth(year: year, month: month, by: delta)
        year = shifted.year
        month = shifted.month
        reloadStats()
    }

    private func reloadStats() {
        guard let info = Dates.persianMonthDays(year: year, month: month) else {
            statsByDate = [:]
            return
        }
        let lastKey = Dates.addDays(info.first, info.count - 1)
        let stats = store.dayStats(from: info.first, to: lastKey)
        var map: [String: DayStats] = [:]
        for stat in stats {
            map[stat.date] = stat
        }
        statsByDate = map
    }

    private func dotColor(for key: String) -> Color {
        guard let stat = statsByDate[key], stat.total > 0, stat.done > 0 else {
            return palette.heat0
        }
        let ratio: Double
        switch store.intensityMode {
        case .perDay:
            ratio = Double(stat.done) / Double(stat.total)
        case .fixed:
            ratio = Double(stat.done) / Double(max(store.fixedMax, 1))
        }
        if ratio <= 0.25 { return palette.heat1 }
        if ratio <= 0.5 { return palette.heat2 }
        if ratio < 1 { return palette.heat3 }
        return palette.heat4
    }

    private func accessibilityLabel(for key: String) -> String {
        let full = Dates.formatFull(key)
        guard let stat = statsByDate[key], stat.total > 0 else {
            return "\(full) — بدون تسک"
        }
        let percent = Int((Double(stat.done) / Double(stat.total) * 100).rounded())
        return "\(full) — \(Dates.fa(stat.done)) از \(Dates.fa(stat.total)) (\(Dates.fa(percent))٪)"
    }
}
