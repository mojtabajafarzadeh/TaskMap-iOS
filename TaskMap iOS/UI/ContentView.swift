import SwiftUI

struct ContentView: View {
    @Environment(TaskStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showSettings = false
    @State private var showGuide = false
    @State private var showSearch = false
    @State private var showCalendar = false

    private var scrollAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.2)
            : .spring(response: 0.35, dampingFraction: 0.86)
    }

    var body: some View {
        ZStack {
            AmbientBackground()
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        if let message = store.dayError ?? store.actionError {
                            errorBanner(message)
                        }
                        statsRow
                        DaySectionView(onOpenCalendar: { showCalendar = true })
                            .id("daily-tasks")
                        activitySection(proxy: proxy)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
                .scrollDismissesKeyboard(.interactively)
                .sheet(isPresented: $showSearch) {
                    SearchSheet { day in
                        store.select(day)
                        withAnimation(scrollAnimation) {
                            proxy.scrollTo("daily-tasks", anchor: .top)
                        }
                    }
                }
                .sheet(isPresented: $showCalendar) {
                    CalendarSheet { day in
                        store.select(day)
                        withAnimation(scrollAnimation) {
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
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("مدیریت تسک‌های روزانه")
                    .font(.vazir(size: 28, weight: .bold))
                    .foregroundStyle(palette.fg)
                Text("برای دیدن تسک‌های هر روز، آن را در تقویم انتخاب کن.")
                    .font(.vazir(size: 14))
                    .foregroundStyle(palette.fgMuted)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 10) {
                    Button {
                        showSearch = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .buttonStyle(GlassIconButtonStyle(palette: palette))
                    .accessibilityLabel("جست‌وجو")
                    Button("راهنما") {
                        showGuide = true
                    }
                    .buttonStyle(GlassPillButtonStyle(palette: palette))
                    Button("تنظیمات") {
                        showSettings = true
                    }
                    .buttonStyle(GlassPillButtonStyle(palette: palette))
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var statsRow: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 12) {
                StatCard(
                    title: "روزهای متوالی کامل",
                    value: Dates.fa(store.summary.streak),
                    icon: "flame.fill",
                    palette: palette,
                    reduceMotion: reduceMotion
                )
                StatCard(
                    title: "روزهای کامل",
                    value: Dates.fa(store.summary.perfect),
                    icon: "checkmark.seal.fill",
                    palette: palette,
                    reduceMotion: reduceMotion
                )
                StatCard(
                    title: "روزهای فعال",
                    value: Dates.fa(store.summary.activeDays),
                    icon: "calendar",
                    palette: palette,
                    reduceMotion: reduceMotion
                )
            }
        }
    }

    // MARK: - Activity overview

    private func activitySection(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("نمای کلی فعالیت‌ها")
                .font(.vazir(size: 18, weight: .semiBold))
                .foregroundStyle(palette.fg)
            GlassSegmentedPicker(
                options: [
                    GlassSegmentedPicker.Option(value: IntensityMode.perDay, title: "بر اساس تسک‌های روز"),
                    GlassSegmentedPicker.Option(value: IntensityMode.fixed, title: "عدد ثابت")
                ],
                selection: Binding(
                    get: { store.intensityMode },
                    set: { store.setIntensityMode($0) }
                ),
                palette: palette
            )
            HeatmapView(
                stats: store.stats,
                today: store.today,
                selected: store.selected,
                mode: store.intensityMode,
                fixedMax: store.fixedMax
            ) { day in
                store.select(day)
                withAnimation(scrollAnimation) {
                    proxy.scrollTo("daily-tasks", anchor: .top)
                }
            }
        }
        .padding(16)
        .glassPanel(palette, cornerRadius: 28)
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
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.danger)
            Text(message)
                .font(.vazir(size: 13))
                .foregroundStyle(palette.danger)
                .lineSpacing(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("بستن") {
                store.clearErrors()
            }
            .buttonStyle(GlassPillButtonStyle(palette: palette))
        }
        .padding(12)
        .glassEffect(
            .regular,
            in: .rect(cornerRadius: 20)
        )
    }
}

private struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let palette: Palette
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.fgMuted)
                Text(title)
                    .font(.vazir(size: 11, weight: .medium))
                    .foregroundStyle(palette.fgMuted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            Text(value)
                .font(.vazir(size: 26, weight: .bold))
                .foregroundStyle(palette.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(
                    reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.35),
                    value: value
                )
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .glassPanel(palette, cornerRadius: 24)
        .accessibilityElement(children: .combine)
    }
}
