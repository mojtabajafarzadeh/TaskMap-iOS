import SwiftUI

struct ContentView: View {
    @Environment(TaskStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var showSettings = false
    @State private var showGuide = false
    @State private var showSearch = false
    @State private var showCalendar = false

    var body: some View {
        ZStack {
            palette.canvas.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        if let message = store.dayError ?? store.actionError {
                            errorBanner(message)
                        }
                        statsRow
                        DaySectionView(onOpenCalendar: { showCalendar = true })
                            .id("daily-tasks")
                        activitySection(proxy: proxy)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
                .sheet(isPresented: $showSearch) {
                    SearchSheet { day in
                        store.select(day)
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo("daily-tasks", anchor: .top)
                        }
                    }
                }
                .sheet(isPresented: $showCalendar) {
                    CalendarSheet { day in
                        store.select(day)
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo("daily-tasks", anchor: .top)
                        }
                    }
                }
            }
        }
        .task {
            await watchMidnight()
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }
        .sheet(isPresented: $showGuide) {
            GuideSheet()
        }
        .environment(\.palette, palette)
        .tint(palette.accent)
        .animation(.easeInOut(duration: 0.3), value: colorScheme)
    }

    private var palette: Palette {
        colorScheme == .dark ? .dark : .light
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("مدیریت تسک‌های روزانه")
                    .font(.vazir(size: 24, weight: .bold))
                    .foregroundStyle(palette.fg)
                Text("برای دیدن تسک‌های هر روز، آن را در تقویم انتخاب کن.")
                    .font(.vazir(size: 13))
                    .foregroundStyle(palette.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Button("جست‌وجو") {
                    showSearch = true
                }
                .buttonStyle(SecondaryButtonStyle(palette: palette))
                Button("راهنما") {
                    showGuide = true
                }
                .buttonStyle(SecondaryButtonStyle(palette: palette))
                Button("تنظیمات") {
                    showSettings = true
                }
                .buttonStyle(SecondaryButtonStyle(palette: palette))
                Spacer(minLength: 0)
            }
        }
    }

    private var statsRow: some View {
        HStack(spacing: 8) {
            StatCard(title: "روزهای متوالی کامل", value: Dates.fa(store.summary.streak), palette: palette)
            StatCard(title: "روزهای کامل", value: Dates.fa(store.summary.perfect), palette: palette)
            StatCard(title: "روزهای فعال", value: Dates.fa(store.summary.activeDays), palette: palette)
        }
    }

    // MARK: - Activity overview

    private func activitySection(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("نمای کلی فعالیت‌ها")
                .font(.vazir(size: 17, weight: .semiBold))
                .foregroundStyle(palette.fg)
            Picker(
                "مبنای شدت رنگ",
                selection: Binding(
                    get: { store.intensityMode },
                    set: { store.setIntensityMode($0) }
                )
            ) {
                Text("بر اساس تسک‌های روز").tag(IntensityMode.perDay)
                Text("عدد ثابت").tag(IntensityMode.fixed)
            }
            .pickerStyle(.segmented)
            HeatmapView(
                stats: store.stats,
                today: store.today,
                selected: store.selected,
                mode: store.intensityMode,
                fixedMax: store.fixedMax
            ) { day in
                store.select(day)
                withAnimation(.easeInOut(duration: 0.3)) {
                    proxy.scrollTo("daily-tasks", anchor: .top)
                }
            }
        }
        .padding(12)
        .card(palette)
    }

    // MARK: - Midnight refresh

    @MainActor
    private func watchMidnight() async {
        while !Task.isCancelled {
            let now = Date()
            let next = Calendar(identifier: .gregorian).nextDate(
                after: now,
                matching: DateComponents(hour: 0, minute: 0, second: 0),
                matchingPolicy: .nextTime
            ) ?? now.addingTimeInterval(60)
            let delay = max(1, next.timeIntervalSinceNow)
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            if Task.isCancelled { break }
            store.refreshToday()
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(message)
                .font(.vazir(size: 13))
                .foregroundStyle(palette.danger)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("بستن") {
                store.clearErrors()
            }
            .buttonStyle(.plain)
            .font(.vazir(size: 12, weight: .medium))
            .foregroundStyle(palette.danger)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(palette.dangerMuted)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(palette.danger.opacity(0.35), lineWidth: 1)
        }
    }
}

private struct StatCard: View {
    let title: String
    let value: String
    let palette: Palette

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.vazir(size: 20, weight: .bold))
                .foregroundStyle(palette.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.vazir(size: 11, weight: .medium))
                .foregroundStyle(palette.fgMuted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .card(palette)
        .accessibilityElement(children: .combine)
    }
}
