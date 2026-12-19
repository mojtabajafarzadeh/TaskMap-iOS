import SwiftUI

struct HeatmapView: View {
    let stats: [DayStats]
    let today: String
    let selected: String
    let mode: IntensityMode
    let fixedMax: Int
    let onSelect: (String) -> Void

    @Environment(\.palette) private var palette

    private let cellSize: CGFloat = 24
    private let gap: CGFloat = 4
    private let corner: CGFloat = 6
    private let monthRowHeight: CGFloat = 16
    private let yearRowHeight: CGFloat = 16
    private let weekdayWidth: CGFloat = 16

    private struct HeatmapDay: Identifiable {
        let key: String

        var id: String { key }
    }

    private struct HeatmapWeek: Identifiable {
        let index: Int
        let days: [HeatmapDay]
        let monthLabel: String?
        let yearId: String

        var id: Int { index }
    }

    private struct YearGroup: Identifiable {
        let year: Int
        let weekCount: Int

        var id: Int { year }
    }

    var body: some View {
        let weeks = buildWeeks()
        let byDate = Dictionary(stats.map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: gap) {
                weekdayColumn
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: gap) {
                        monthRow(weeks: weeks)
                        HStack(alignment: .top, spacing: gap) {
                            ForEach(weeks) { week in
                                VStack(spacing: gap) {
                                    ForEach(week.days) { day in
                                        cell(for: day, stat: byDate[day.key])
                                    }
                                }
                            }
                        }
                        yearRow(weeks: weeks)
                    }
                    .padding(.trailing, 30)
                }
                .defaultScrollAnchor(.trailing)
            }
            legend
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: - Grid data

    private func buildWeeks() -> [HeatmapWeek] {
        let range = Dates.rangeFor(today: today)
        var weeks: [HeatmapWeek] = []
        weeks.reserveCapacity(Dates.WEEKS)
        var previousMonthId: String?

        for index in 0..<Dates.WEEKS {
            var days: [HeatmapDay] = []
            days.reserveCapacity(7)
            var monthLabel: String?

            for row in 0..<7 {
                let key = Dates.addDays(range.start, index * 7 + row)
                days.append(HeatmapDay(key: key))
                let monthId = Dates.persianMonthId(key)
                if monthLabel == nil, monthId != previousMonthId {
                    monthLabel = Dates.formatMonth(key)
                }
                previousMonthId = monthId
            }

            let firstKey = days[0].key
            weeks.append(
                HeatmapWeek(
                    index: index,
                    days: days,
                    monthLabel: monthLabel,
                    yearId: Dates.persianYearId(firstKey)
                )
            )
        }
        return weeks
    }

    private func yearGroups(_ weeks: [HeatmapWeek]) -> [YearGroup] {
        var groups: [YearGroup] = []
        for week in weeks {
            let year = Int(week.yearId) ?? 0
            if let last = groups.last, last.year == year {
                groups[groups.count - 1] = YearGroup(year: year, weekCount: last.weekCount + 1)
            } else {
                groups.append(YearGroup(year: year, weekCount: 1))
            }
        }
        return groups
    }

    // MARK: - Labels

    private var weekdayColumn: some View {
        VStack(spacing: gap) {
            Color.clear
                .frame(width: weekdayWidth, height: monthRowHeight)
            ForEach(0..<7, id: \.self) { row in
                if let label = weekdayLabel(for: row) {
                    Text(label)
                        .font(.vazir(size: 10, weight: .medium))
                        .foregroundStyle(palette.fgMuted)
                        .frame(width: weekdayWidth, height: cellSize)
                } else {
                    Color.clear
                        .frame(width: weekdayWidth, height: cellSize)
                }
            }
        }
    }

    private func weekdayLabel(for row: Int) -> String? {
        switch row {
        case 0: return "ش"
        case 2: return "د"
        case 4: return "چ"
        case 6: return "ج"
        default: return nil
        }
    }

    private func monthRow(weeks: [HeatmapWeek]) -> some View {
        HStack(spacing: gap) {
            ForEach(weeks) { week in
                Color.clear
                    .frame(width: cellSize, height: monthRowHeight)
                    .overlay(alignment: .leading) {
                        if let label = week.monthLabel {
                            Text(label)
                                .font(.vazir(size: 10, weight: .medium))
                                .foregroundStyle(palette.fgMuted)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
            }
        }
    }

    private func yearRow(weeks: [HeatmapWeek]) -> some View {
        let groups = yearGroups(weeks)
        return HStack(spacing: gap) {
            ForEach(groups) { group in
                Text(Dates.fa(group.year, grouping: false))
                    .font(.vazir(size: 10, weight: .medium))
                    .foregroundStyle(palette.fgMuted)
                    .frame(
                        width: width(forWeeks: group.weekCount),
                        height: yearRowHeight,
                        alignment: .center
                    )
            }
        }
    }

    private func width(forWeeks count: Int) -> CGFloat {
        CGFloat(count) * cellSize + CGFloat(max(count - 1, 0)) * gap
    }

    // MARK: - Cells

    private func cell(for day: HeatmapDay, stat: DayStats?) -> some View {
        let isSelected = day.key == selected
        let isToday = day.key == today
        let isFuture = day.key > today
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)

        return Button {
            onSelect(day.key)
        } label: {
            shape
                .fill(heatColor(for: stat))
                .frame(width: cellSize, height: cellSize)
                .overlay {
                    if isToday {
                        shape.strokeBorder(palette.accent, lineWidth: 1)
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: corner + 4, style: .continuous)
                            .stroke(palette.accent, lineWidth: 2)
                            .padding(-2)
                    }
                }
                .opacity(isFuture && !isSelected ? 0.5 : 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableScaleStyle())
        .accessibilityLabel(accessibilityLabel(for: day.key, stat: stat))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    private func heatColor(for stat: DayStats?) -> Color {
        guard let stat, stat.total > 0, stat.done > 0 else { return palette.heat0 }
        let ratio: Double
        switch mode {
        case .perDay:
            ratio = Double(stat.done) / Double(stat.total)
        case .fixed:
            ratio = Double(stat.done) / Double(max(fixedMax, 1))
        }
        if ratio <= 0.25 { return palette.heat1 }
        if ratio <= 0.5 { return palette.heat2 }
        if ratio < 1 { return palette.heat3 }
        return palette.heat4
    }

    private func accessibilityLabel(for key: String, stat: DayStats?) -> String {
        let full = Dates.formatFull(key)
        guard let stat, stat.total > 0 else {
            return "\(full) — بدون تسک"
        }
        let percent = Int((Double(stat.done) / Double(stat.total) * 100).rounded())
        return "\(full) — \(Dates.fa(stat.done)) از \(Dates.fa(stat.total)) (\(Dates.fa(percent))٪)"
    }

    // MARK: - Legend

    private var legend: some View {
        HStack(spacing: 4) {
            Text("کم")
                .font(.vazir(size: 11))
                .foregroundStyle(palette.fgMuted)
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(legendColor(index))
                    .frame(width: 12, height: 12)
                    .overlay {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(palette.border.opacity(0.4), lineWidth: 0.5)
                    }
            }
            Text("زیاد")
                .font(.vazir(size: 11))
                .foregroundStyle(palette.fgMuted)
        }
        .padding(.top, 2)
    }

    private func legendColor(_ index: Int) -> Color {
        switch index {
        case 0: return palette.heat0
        case 1: return palette.heat1
        case 2: return palette.heat2
        case 3: return palette.heat3
        default: return palette.heat4
        }
    }
}
