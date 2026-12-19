import SwiftUI
import UniformTypeIdentifiers

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct EditTitleSheet: View {
    let task: TaskItem

    @Environment(TaskStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @FocusState private var focused: Bool

    init(task: TaskItem) {
        self.task = task
        _title = State(initialValue: task.title)
    }

    private var trimmed: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("ویرایش عنوان")
                    .font(.vazir(size: 20, weight: .bold))
                    .foregroundStyle(palette.fg)
                Text(Dates.formatFull(store.selected))
                    .font(.vazir(size: 13))
                    .foregroundStyle(palette.fgMuted)
                if task.type == .daily {
                    Text("این تسک روزانه است؛ عنوان برای همهٔ روزها عوض می‌شود.")
                        .font(.vazir(size: 12))
                        .foregroundStyle(palette.fgMuted)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            TextField("عنوان تسک", text: $title)
                .font(.vazir(size: 15))
                .foregroundStyle(palette.fg)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .glassField(palette)
                .focused($focused)
                .onChange(of: title) { _, value in
                    if value.count > 200 {
                        title = String(value.prefix(200))
                    }
                }
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                Button("انصراف") {
                    dismiss()
                }
                .buttonStyle(GlassPillButtonStyle(palette: palette))
                Button("ذخیره") {
                    store.rename(task, title: trimmed)
                    dismiss()
                }
                .buttonStyle(
                    GlassPillButtonStyle(
                        palette: palette,
                        isEnabled: !trimmed.isEmpty,
                        weight: .semiBold,
                        horizontalPadding: 18
                    )
                )
                .disabled(trimmed.isEmpty)
                .animation(.easeInOut(duration: 0.2), value: trimmed.isEmpty)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, .rightToLeft)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if !Task.isCancelled {
                focused = true
            }
        }
    }
}


struct SettingsSheet: View {
    private enum BackupStatus {
        case success(String)
        case failure(String)
    }

    @Environment(TaskStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var maxText = ""
    @FocusState private var maxFocused: Bool
    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingBackup: TaskBackup?
    @State private var showImportChoice = false
    @State private var backupStatus: BackupStatus?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Text("تنظیمات")
                        .font(.vazir(size: 20, weight: .bold))
                        .foregroundStyle(palette.fg)
                    Spacer(minLength: 0)
                    Button("بستن") {
                        commitAndClose()
                    }
                    .buttonStyle(GlassPillButtonStyle(palette: palette))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("حداکثر سبز کامل")
                        .font(.vazir(size: 15, weight: .semiBold))
                        .foregroundStyle(palette.fg)
                    TextField("", text: $maxText)
                        .font(.vazir(size: 15))
                        .foregroundStyle(palette.fg)
                        .keyboardType(.numberPad)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 48)
                        .glassField(palette)
                        .focused($maxFocused)
                        .onSubmit {
                            commitMax()
                        }
                    Text("این عدد وقتی استفاده می‌شود که مبنای شدت رنگ روی «عدد ثابت» باشد.")
                        .font(.vazir(size: 12))
                        .foregroundStyle(palette.fgMuted)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                sectionDivider

                VStack(alignment: .leading, spacing: 12) {
                    Text("یادآور روزانه")
                        .font(.vazir(size: 15, weight: .semiBold))
                        .foregroundStyle(palette.fg)
                    Toggle(
                        "فعال",
                        isOn: Binding(
                            get: { store.reminderEnabled },
                            set: { store.setReminderEnabled($0) }
                        )
                    )
                    .font(.vazir(size: 14))
                    .foregroundStyle(palette.fg)
                    .tint(palette.primary)
                    if store.reminderEnabled {
                        DatePicker(
                            "ساعت",
                            selection: reminderTimeBinding,
                            displayedComponents: .hourAndMinute
                        )
                        .font(.vazir(size: 14))
                        .foregroundStyle(palette.fg)
                        .environment(\.locale, Locale(identifier: "fa_IR"))
                    }
                    if store.reminderPermissionDenied {
                        Text("دسترسی اعلان رد شده است؛ برای فعال شدن یادآور، اعلان‌ها را در تنظیمات گوشی روشن کن.")
                            .font(.vazir(size: 12))
                            .foregroundStyle(palette.danger)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                sectionDivider

                VStack(alignment: .leading, spacing: 12) {
                    Text("پشتیبان‌گیری و بازیابی")
                        .font(.vazir(size: 15, weight: .semiBold))
                        .foregroundStyle(palette.fg)
                    HStack(spacing: 10) {
                        Button("خروجی گرفتن") {
                            startExport()
                        }
                        .buttonStyle(GlassPillButtonStyle(palette: palette))
                        Button("بازیابی از فایل") {
                            backupStatus = nil
                            showImporter = true
                        }
                        .buttonStyle(GlassPillButtonStyle(palette: palette))
                    }
                    backupStatusView
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollDismissesKeyboard(.interactively)
        .environment(\.layoutDirection, .rightToLeft)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            maxText = Dates.fa(store.fixedMax)
        }
        .onChange(of: maxFocused) { _, focused in
            if !focused {
                commitMax()
            }
        }
        .onChange(of: store.fixedMax) { _, value in
            if !maxFocused {
                maxText = Dates.fa(value)
            }
        }
        .onDisappear {
            store.setFixedMax(parseFixedMax(maxText))
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "taskmap-backup"
        ) { result in
            handleExport(result)
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json]
        ) { result in
            handleImport(result)
        }
        .confirmationDialog(
            "بازیابی فایل پشتیبان",
            isPresented: $showImportChoice,
            titleVisibility: .visible
        ) {
            Button("جایگزینی داده‌های فعلی", role: .destructive) {
                applyPendingImport(mode: .replace)
            }
            Button("ادغام با داده‌های فعلی") {
                applyPendingImport(mode: .merge)
            }
            Button("انصراف", role: .cancel) {
                pendingBackup = nil
            }
        } message: {
            Text(pendingBackupMessage)
        }
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(palette.borderMuted)
            .frame(height: 1)
    }

    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                let calendar = Calendar(identifier: .gregorian)
                var components = calendar.dateComponents([.year, .month, .day], from: Date())
                components.hour = store.reminderHour
                components.minute = store.reminderMinute
                return calendar.date(from: components) ?? Date()
            },
            set: { date in
                let calendar = Calendar(identifier: .gregorian)
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                store.setReminderTime(hour: parts.hour ?? 20, minute: parts.minute ?? 0)
            }
        )
    }

    private func commitMax() {
        let value = parseFixedMax(maxText)
        store.setFixedMax(value)
        maxText = Dates.fa(store.fixedMax)
    }

    private func commitAndClose() {
        commitMax()
        dismiss()
    }

    private func parseFixedMax(_ text: String) -> Int {
        let normalized = normalizeDigits(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(normalized), (1...1_000_000).contains(value) else { return 1 }
        return value
    }

    private func normalizeDigits(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x06F0...0x06F9:
                if let converted = UnicodeScalar(scalar.value - 0x06F0 + 48) {
                    result.unicodeScalars.append(converted)
                }
            case 0x0660...0x0669:
                if let converted = UnicodeScalar(scalar.value - 0x0660 + 48) {
                    result.unicodeScalars.append(converted)
                }
            case 0x066C, 0x060C, 0x002C, 0x20:
                continue
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    @ViewBuilder
    private var backupStatusView: some View {
        if let backupStatus {
            switch backupStatus {
            case .success(let message):
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.primary)
                    Text(message)
                        .font(.vazir(size: 12, weight: .medium))
                        .foregroundStyle(palette.primary)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .failure(let message):
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.danger)
                    Text(message)
                        .font(.vazir(size: 12, weight: .medium))
                        .foregroundStyle(palette.danger)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var pendingBackupMessage: String {
        let count = pendingBackup?.tasks.count ?? 0
        return "این فایل \(Dates.fa(count)) تسک دارد. داده‌های فعلی جایگزین شوند یا با آن‌ها ادغام شود؟"
    }

    private func startExport() {
        backupStatus = nil
        switch store.exportBackupData() {
        case .success(let data):
            exportDocument = BackupDocument(data: data)
            showExporter = true
        case .failure:
            backupStatus = .failure("گرفتن خروجی ناموفق بود.")
        }
    }

    private func handleExport(_ result: Result<URL, Error>) {
        exportDocument = nil
        switch result {
        case .success:
            backupStatus = .success("خروجی با موفقیت ذخیره شد.")
        case .failure(let error):
            if isCancellation(error) {
                backupStatus = nil
            } else {
                backupStatus = .failure("گرفتن خروجی ناموفق بود.")
            }
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        backupStatus = nil
        pendingBackup = nil
        switch result {
        case .failure(let error):
            if isCancellation(error) {
                return
            }
            backupStatus = .failure("خواندن فایل پشتیبان ناموفق بود.")
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                switch store.decodeBackup(data) {
                case .success(let backup):
                    pendingBackup = backup
                    showImportChoice = true
                case .failure(let error):
                    backupStatus = .failure(error.localizedDescription)
                }
            } catch {
                backupStatus = .failure("خواندن فایل پشتیبان ناموفق بود.")
            }
        }
    }

    private func applyPendingImport(mode: BackupImportMode) {
        guard let backup = pendingBackup else { return }
        pendingBackup = nil
        switch store.applyBackup(backup, mode: mode) {
        case .success(let result):
            switch mode {
            case .replace:
                backupStatus = .success(
                    "جایگزینی با موفقیت انجام شد: \(Dates.fa(result.addedTasks)) تسک."
                )
            case .merge:
                backupStatus = .success(
                    "ادغام با موفقیت انجام شد: \(Dates.fa(result.addedTasks)) تسک افزوده و \(Dates.fa(result.mergedTasks)) تسک ادغام شد."
                )
            }
        case .failure(let error):
            backupStatus = .failure(error.localizedDescription)
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError
    }
}


struct GuideSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    private let points = [
        "تیک زدن هر تسک همان «تأیید انجام» است؛ برای برگرداندن، دوباره روی همان دکمه بزن.",
        "افزودن، ویرایش و حذف تسک‌ها همین‌جا در اپ انجام می‌شود.",
        "همهٔ داده‌ها فقط روی همین گوشی ذخیره می‌شود؛ اپ کاملاً آفلاین کار می‌کند.",
        "«امروز» با منطقهٔ زمانی دستگاه حساب می‌شود.",
        "نقشهٔ فعالیت ۵۳ هفتهٔ اخیر را نشان می‌دهد؛ هر روز را انتخاب کن تا تسک‌هایش را ببینی."
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Text("راهنمای تسک‌مپ")
                    .font(.vazir(size: 20, weight: .bold))
                    .foregroundStyle(palette.fg)
                Spacer(minLength: 0)
                Button("بستن") {
                    dismiss()
                }
                .buttonStyle(GlassPillButtonStyle(palette: palette))
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(points, id: \.self) { point in
                        HStack(alignment: .top, spacing: 10) {
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 6, height: 6)
                                .padding(.top, 7)
                            Text(point)
                                .font(.vazir(size: 14))
                                .foregroundStyle(palette.fg)
                                .lineSpacing(3)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, .rightToLeft)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}


struct SearchSheet: View {
    let onSelectDate: (String) -> Void

    @Environment(TaskStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var groups: [TaskSearchGroup] = []
    @FocusState private var searchFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("جست‌وجوی تسک‌ها")
                    .font(.vazir(size: 20, weight: .bold))
                    .foregroundStyle(palette.fg)
                Spacer(minLength: 0)
                Button("بستن") {
                    dismiss()
                }
                .buttonStyle(GlassPillButtonStyle(palette: palette))
            }
            TextField("جست‌وجوی عنوان تسک...", text: $query)
                .font(.vazir(size: 15))
                .foregroundStyle(palette.fg)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .glassField(palette)
                .focused($searchFocused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onChange(of: query) { _, value in
                    groups = store.searchTasks(value)
                }
            resultsView
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, .rightToLeft)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            groups = store.searchTasks(query)
        }
        .task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if !Task.isCancelled {
                searchFocused = true
            }
        }
    }

    @ViewBuilder
    private var resultsView: some View {
        if trimmedQuery.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.fgMuted.opacity(0.7))
                Text("بخشی از عنوان تسک را بنویس تا در همهٔ روزها پیدا شود.")
                    .font(.vazir(size: 13))
                    .foregroundStyle(palette.fgMuted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 24)
        } else if groups.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "checklist")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.fgMuted.opacity(0.7))
                Text("تسکی با این عنوان پیدا نشد.")
                    .font(.vazir(size: 13))
                    .foregroundStyle(palette.fgMuted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 24)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(Dates.formatFull(group.date))
                                .font(.vazir(size: 13, weight: .semiBold))
                                .foregroundStyle(palette.fgMuted)
                            VStack(spacing: 8) {
                                ForEach(group.results) { result in
                                    Button {
                                        onSelectDate(result.date)
                                        dismiss()
                                    } label: {
                                        resultRow(result)
                                    }
                                    .buttonStyle(PressableScaleStyle())
                                    .accessibilityLabel(accessibilityLabel(for: result))
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func resultRow(_ result: TaskSearchResult) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: result.done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(result.done ? palette.primary : palette.fgMuted)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 6) {
                Text(result.title)
                    .font(.vazir(size: 14))
                    .foregroundStyle(result.done ? palette.fgMuted : palette.fg)
                    .strikethrough(result.done, color: palette.fgMuted)
                    .lineSpacing(4)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if result.type != .once {
                    Text(result.type == .daily ? "🔁 روزانه" : "📅 هفتگی")
                        .font(.vazir(size: 11, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentMuted))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .tile(palette, cornerRadius: 20)
        .contentShape(Rectangle())
    }

    private func accessibilityLabel(for result: TaskSearchResult) -> String {
        let state = result.done ? "انجام‌شده" : "انجام‌نشده"
        return "\(Dates.formatFull(result.date)) — \(result.title) — \(state)"
    }
}
