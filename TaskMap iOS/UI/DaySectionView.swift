import SwiftUI

struct DaySectionView: View {
    private enum DayTaskFilter: String, CaseIterable {
        case all
        case open
        case done
    }

    let onOpenCalendar: () -> Void

    @Environment(TaskStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var filter: DayTaskFilter = .all
    @State private var newTitle = ""
    @State private var showAddDialog = false
    @State private var pendingTitle = ""
    @State private var showWeekdayPicker = false
    @State private var weeklySelection: Set<Int> = []
    @State private var editingTask: TaskItem?
    @State private var deletingTask: TaskItem?
    @FocusState private var inputFocused: Bool

    private var trimmedTitle: String {
        newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var doneCount: Int {
        store.tasks.filter(\.done).count
    }

    private var totalCount: Int {
        store.tasks.count
    }

    private var percent: Int {
        guard totalCount > 0 else { return 0 }
        return Int((Double(doneCount) / Double(totalCount) * 100).rounded())
    }

    private var listAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.15)
            : .spring(response: 0.35, dampingFraction: 0.85)
    }

    private var filteredTasks: [TaskItem] {
        switch filter {
        case .all:
            return store.tasks
        case .open:
            return store.tasks.filter { !$0.done }
        case .done:
            return store.tasks.filter(\.done)
        }
    }

    private var emptyMessage: String {
        if totalCount == 0 {
            return "تسکی برای این روز نیست."
        }
        switch filter {
        case .open:
            return "تسک انجام‌نشده‌ای برای این روز نیست."
        case .done:
            return "تسک انجام‌شده‌ای برای این روز نیست."
        case .all:
            return "تسکی برای این روز نیست."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            dayHeader
            if totalCount > 0 {
                progressSection
            }
            inputRow
            if store.selected != store.today {
                Text(dayHint)
                    .font(.vazir(size: 12))
                    .foregroundStyle(palette.fgMuted)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GlassSegmentedPicker(
                options: [
                    GlassSegmentedPicker.Option(value: DayTaskFilter.all, title: "همه"),
                    GlassSegmentedPicker.Option(value: DayTaskFilter.open, title: "انجام‌نشده"),
                    GlassSegmentedPicker.Option(value: DayTaskFilter.done, title: "انجام‌شده")
                ],
                selection: $filter,
                palette: palette
            )
            taskList
        }
        .padding(16)
        .glassPanel(palette, cornerRadius: 28)
        .sheet(item: $editingTask) { task in
            EditTitleSheet(task: task)
        }
    }

    // MARK: - Day header

    private var dayHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(Dates.formatFull(store.selected))
                    .font(.vazir(size: 20, weight: .bold))
                    .foregroundStyle(palette.fg)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                if store.selected == store.today {
                    Text("امروز")
                        .font(.vazir(size: 12, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.accentMuted))
                        .overlay(Capsule().stroke(palette.accent.opacity(0.35), lineWidth: 1))
                }
            }
            Spacer(minLength: 0)
            if store.selected != store.today {
                Button("برگشت به امروز") {
                    store.select(store.today)
                }
                .buttonStyle(GlassPillButtonStyle(palette: palette))
            }
            Button {
                onOpenCalendar()
            } label: {
                Image(systemName: "calendar")
            }
            .buttonStyle(GlassIconButtonStyle(palette: palette))
            .accessibilityLabel("تقویم")
        }
    }

    // MARK: - Progress

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Dates.fa(doneCount)) از \(Dates.fa(totalCount)) تسک انجام شده (\(Dates.fa(percent))٪)")
                .font(.vazir(size: 13, weight: .medium))
                .foregroundStyle(palette.fgMuted)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.track)
                    Capsule()
                        .fill(palette.primary)
                        .frame(width: max(0, proxy.size.width * CGFloat(doneCount) / CGFloat(max(totalCount, 1))))
                }
            }
            .frame(height: 8)
            .animation(listAnimation, value: doneCount)
            .animation(listAnimation, value: totalCount)
        }
    }

    // MARK: - Input

    private var inputRow: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 10) {
                TextField("تسک جدید...", text: $newTitle)
                    .font(.vazir(size: 15))
                    .foregroundStyle(palette.fg)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 48)
                    .glassField(palette, cornerRadius: 22)
                    .focused($inputFocused)
                    .onSubmit {
                        requestAdd()
                    }
                    .onChange(of: newTitle) { _, value in
                        if value.count > 200 {
                            newTitle = String(value.prefix(200))
                        }
                    }
                Button {
                    requestAdd()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(trimmedTitle.isEmpty ? palette.fgMuted : palette.accent)
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                        .glassEffect(
                            .regular.interactive(),
                            in: Circle()
                        )
                }
                .buttonStyle(PressableScaleStyle())
                .disabled(trimmedTitle.isEmpty)
                .opacity(trimmedTitle.isEmpty ? 0.65 : 1)
                .animation(listAnimation, value: trimmedTitle.isEmpty)
                .accessibilityLabel("افزودن تسک")
                .accessibilityHint("تسک جدید را به همین روز اضافه می‌کند")
            }
        }
        .confirmationDialog(
            "«\(pendingTitle)»",
            isPresented: $showAddDialog,
            titleVisibility: .visible
        ) {
            Button(store.selected == store.today ? "فقط برای امروز" : "فقط برای این روز") {
                store.addTask(title: pendingTitle, type: .once)
                finishAdd()
            }
            Button("🔁 تکرار هر روز") {
                store.addTask(title: pendingTitle, type: .daily)
                finishAdd()
            }
            Button("📅 روزهای هفته") {
                weeklySelection = []
                showWeekdayPicker = true
            }
            Button("انصراف", role: .cancel) {}
        } message: {
            Text(addDialogMessage)
        }
        .sheet(isPresented: $showWeekdayPicker) {
            weekdayPickerSheet
        }
    }

    private static let weekdaySymbols = ["ش", "ی", "د", "س", "چ", "پ", "ج"]

    private var weekdayPickerSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("روزهای هفته")
                    .font(.vazir(size: 20, weight: .bold))
                    .foregroundStyle(palette.fg)
                Text("«\(pendingTitle)»")
                    .font(.vazir(size: 14, weight: .medium))
                    .foregroundStyle(palette.fgMuted)
                    .lineLimit(2)
                    .lineSpacing(3)
            }
            GlassEffectContainer(spacing: 4) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7),
                    spacing: 6
                ) {
                    ForEach(Array(Self.weekdaySymbols.enumerated()), id: \.offset) { pair in
                        weekdayChip(index: pair.offset, label: pair.element)
                    }
                }
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    Button("انصراف") {
                        showWeekdayPicker = false
                    }
                    .buttonStyle(GlassPillButtonStyle(palette: palette))
                    Button("افزودن") {
                        let days = weeklySelection.sorted()
                        store.addTask(title: pendingTitle, type: .weekly, weekdays: days)
                        showWeekdayPicker = false
                        finishAdd()
                    }
                    .buttonStyle(
                        GlassPillButtonStyle(
                            palette: palette,
                            isEnabled: !weeklySelection.isEmpty,
                            weight: .semiBold,
                            horizontalPadding: 18
                        )
                    )
                    .disabled(weeklySelection.isEmpty)
                    .animation(listAnimation, value: weeklySelection.isEmpty)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, .rightToLeft)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func toggleWeekday(_ index: Int) {
        if weeklySelection.contains(index) {
            weeklySelection.remove(index)
        } else {
            weeklySelection.insert(index)
        }
    }

    private func weekdayChip(index: Int, label: String) -> some View {
        let isSelected = weeklySelection.contains(index)
        return Button {
            withAnimation(listAnimation) {
                toggleWeekday(index)
            }
        } label: {
            weekdayChipLabel(label, isSelected: isSelected)
        }
        .buttonStyle(PressableScaleStyle())
        .accessibilityLabel(Dates.weekdayNames[index])
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    @ViewBuilder
    private func weekdayChipLabel(_ label: String, isSelected: Bool) -> some View {
        let text = Text(label)
            .font(.vazir(size: 15, weight: isSelected ? .bold : .medium))
            .foregroundStyle(isSelected ? palette.accent : palette.fgMuted)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        if isSelected {
            text
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            text
        }
    }

    private func requestAdd() {
        let title = trimmedTitle
        guard !title.isEmpty else { return }
        pendingTitle = title
        showAddDialog = true
    }

    private func finishAdd() {
        newTitle = ""
        inputFocused = false
    }

    private var addDialogMessage: String {
        let base = "این تسک برای چه روزهایی باشد؟"
        guard store.selected != store.today else { return base }
        if store.selected < store.today {
            return base + "\nاین روز گذشته است؛ تسک روزانه از \(Dates.formatFull(store.today)) شروع می‌شود و در این روز دیده نمی‌شود."
        } else {
            return base + "\nاین روز در آینده است؛ تسک روزانه از \(Dates.formatFull(store.selected)) به بعد تکرار می‌شود."
        }
    }

    private var dayHint: String {
        if store.selected < store.today {
            return "این روز گذشته است: تسک تک‌روزه برای همین روز ثبت می‌شود، اما تسک روزانه از امروز شروع می‌شود."
        } else {
            return "این روز آینده است: تسک تک‌روزه برای همین روز ثبت می‌شود و تسک روزانه از همین روز به بعد تکرار می‌شود."
        }
    }

    // MARK: - Task list

    @ViewBuilder
    private var taskList: some View {
        if filteredTasks.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "checklist")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.fgMuted.opacity(0.7))
                Text(emptyMessage)
                    .font(.vazir(size: 13))
                    .foregroundStyle(palette.fgMuted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 20)
        } else {
            VStack(spacing: 8) {
                ForEach(filteredTasks) { task in
                    TaskRowView(
                        task: task,
                        palette: palette,
                        onToggle: { store.toggle(task) },
                        onEdit: { editingTask = task },
                        onDelete: { deletingTask = task }
                    )
                }
            }
            .animation(listAnimation, value: filteredTasks)
            .confirmationDialog(
                deleteDialogTitle,
                isPresented: deleteDialogBinding,
                titleVisibility: .visible
            ) {
                if let task = deletingTask {
                    if task.type == .once {
                        Button("حذف", role: .destructive) {
                            store.delete(task, scope: .all)
                            deletingTask = nil
                        }
                    } else {
                        Button(store.selected == store.today ? "فقط برای امروز" : "فقط برای این روز") {
                            store.delete(task, scope: .today)
                            deletingTask = nil
                        }
                        Button("برای همه روزها (از این روز به بعد)", role: .destructive) {
                            store.delete(task, scope: .all)
                            deletingTask = nil
                        }
                    }
                }
                Button("انصراف", role: .cancel) {
                    deletingTask = nil
                }
            }
        }
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(
            get: { deletingTask != nil },
            set: { presented in
                if !presented {
                    deletingTask = nil
                }
            }
        )
    }

    private var deleteDialogTitle: String {
        guard let task = deletingTask else { return "" }
        switch task.type {
        case .once:
            return "این تسک فقط مخصوص همین روز است. حذف شود؟"
        case .daily:
            return "این تسک هر روز تکرار می‌شود. چطور حذف شود؟"
        case .weekly:
            return "این تسک هر هفته تکرار می‌شود. چطور حذف شود؟"
        }
    }
}

private struct TaskRowView: View {
    let task: TaskItem
    let palette: Palette
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(task.done ? palette.primary : palette.fgMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
            }
            .buttonStyle(PressableScaleStyle())
            .accessibilityLabel(task.done ? "برگرداندن به انجام‌نشده" : "علامت‌زدن به‌عنوان انجام‌شده")

            VStack(alignment: .leading, spacing: 6) {
                Text(task.title)
                    .font(.vazir(size: 15))
                    .foregroundStyle(task.done ? palette.fgMuted : palette.fg)
                    .strikethrough(task.done, color: palette.fgMuted)
                    .lineSpacing(4)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if task.type != .once {
                    Text(task.type == .daily ? "🔁 روزانه" : "📅 هفتگی")
                        .font(.vazir(size: 11, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentMuted))
                }
            }
            .padding(.top, 11)
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu {
                Button {
                    onEdit()
                } label: {
                    Label("ویرایش", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("حذف", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.fgMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("گزینه‌های تسک")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .tile(palette, cornerRadius: 20)
    }
}
