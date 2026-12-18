import SwiftUI

struct DaySectionView: View {
    let onOpenCalendar: () -> Void

    @Environment(TaskStore.self) private var store
    @Environment(\.palette) private var palette

    @State private var newTitle = ""
    @State private var showAddDialog = false
    @State private var pendingTitle = ""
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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            dayHeader
            if totalCount > 0 {
                progressSection
            }
            inputRow
            if store.selected != store.today {
                Text(dayHint)
                    .font(.vazir(size: 12))
                    .foregroundStyle(palette.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            taskList
        }
        .padding(12)
        .card(palette)
        .sheet(item: $editingTask) { task in
            EditTitleSheet(task: task)
        }
    }

    // MARK: - Day header

    private var dayHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Dates.formatFull(store.selected))
                    .font(.vazir(size: 17, weight: .semiBold))
                    .foregroundStyle(palette.fg)
                if store.selected == store.today {
                    Text("امروز")
                        .font(.vazir(size: 12, weight: .medium))
                        .foregroundStyle(palette.accent)
                }
            }
            Spacer(minLength: 0)
            if store.selected != store.today {
                Button("برگشت به امروز") {
                    store.select(store.today)
                }
                .buttonStyle(SecondaryButtonStyle(palette: palette))
            }
            Button {
                onOpenCalendar()
            } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .medium))
            }
            .buttonStyle(SecondaryButtonStyle(palette: palette))
            .accessibilityLabel("تقویم")
        }
    }

    // MARK: - Progress

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 6) {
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
            .animation(.easeInOut(duration: 0.25), value: doneCount)
            .animation(.easeInOut(duration: 0.25), value: totalCount)
        }
    }

    // MARK: - Input

    private var inputRow: some View {
        HStack(spacing: 8) {
            TextField("تسک جدید...", text: $newTitle)
                .font(.vazir(size: 15))
                .foregroundStyle(palette.fg)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(palette.input)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                }
                .focused($inputFocused)
                .onSubmit {
                    requestAdd()
                }
                .onChange(of: newTitle) { _, value in
                    if value.count > 200 {
                        newTitle = String(value.prefix(200))
                    }
                }
            Button("افزودن") {
                requestAdd()
            }
            .buttonStyle(PrimaryButtonStyle(palette: palette, isEnabled: !trimmedTitle.isEmpty))
            .disabled(trimmedTitle.isEmpty)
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
            Button("انصراف", role: .cancel) {}
        } message: {
            Text(addDialogMessage)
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
        if store.tasks.isEmpty {
            Text("تسکی برای این روز نیست.")
                .font(.vazir(size: 13))
                .foregroundStyle(palette.fgMuted)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 16)
        } else {
            VStack(spacing: 8) {
                ForEach(store.tasks) { task in
                    TaskRowView(
                        task: task,
                        palette: palette,
                        onToggle: { store.toggle(task) },
                        onEdit: { editingTask = task },
                        onDelete: { deletingTask = task }
                    )
                }
            }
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
        return task.type == .daily
            ? "این تسک هر روز تکرار می‌شود. چطور حذف شود؟"
            : "این تسک فقط مخصوص همین روز است. حذف شود؟"
    }
}

private struct TaskRowView: View {
    let task: TaskItem
    let palette: Palette
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Button(action: onToggle) {
                Image(systemName: task.done ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(task.done ? palette.primary : palette.fgMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.done ? "برگرداندن به انجام‌نشده" : "علامت‌زدن به‌عنوان انجام‌شده")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.vazir(size: 15))
                    .foregroundStyle(task.done ? palette.fgMuted : palette.fg)
                    .strikethrough(task.done, color: palette.fgMuted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if task.type == .daily {
                    Text("🔁 روزانه")
                        .font(.vazir(size: 11, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(palette.accentMuted)
                        )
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
        .padding(.horizontal, 4)
        .card(palette)
    }
}
