import Foundation
import Observation
import SwiftUI
import UIKit

enum IntensityMode: String, CaseIterable {
    case perDay = "per-day"
    case fixed
}

@MainActor
@Observable
final class TaskStore {
    private let core: TaskCore?

    private(set) var today: String
    private(set) var selected: String
    var tasks: [TaskItem] = []
    var stats: [DayStats] = []
    var summary: ActivitySummary = .zero
    var actionError: String?
    var dayError: String?
    private(set) var reminderPermissionDenied = false

    @ObservationIgnored
    @AppStorage("intensityMode") private var storedIntensityMode: IntensityMode = .perDay

    @ObservationIgnored
    @AppStorage("fixedMax") private var storedFixedMax: Int = 4

    @ObservationIgnored
    @AppStorage("reminderEnabled") private var storedReminderEnabled = false

    @ObservationIgnored
    @AppStorage("reminderHour") private var storedReminderHour: Int = 20

    @ObservationIgnored
    @AppStorage("reminderMinute") private var storedReminderMinute: Int = 0

    var intensityMode: IntensityMode {
        get {
            access(keyPath: \.intensityMode)
            return storedIntensityMode
        }
        set {
            withMutation(keyPath: \.intensityMode) {
                storedIntensityMode = newValue
            }
        }
    }

    var fixedMax: Int {
        get {
            access(keyPath: \.fixedMax)
            return storedFixedMax
        }
        set {
            withMutation(keyPath: \.fixedMax) {
                storedFixedMax = newValue
            }
        }
    }

    var reminderEnabled: Bool {
        get {
            access(keyPath: \.reminderEnabled)
            return storedReminderEnabled
        }
        set {
            withMutation(keyPath: \.reminderEnabled) {
                storedReminderEnabled = newValue
            }
        }
    }

    var reminderHour: Int {
        get {
            access(keyPath: \.reminderHour)
            return storedReminderHour
        }
        set {
            withMutation(keyPath: \.reminderHour) {
                storedReminderHour = newValue
            }
        }
    }

    var reminderMinute: Int {
        get {
            access(keyPath: \.reminderMinute)
            return storedReminderMinute
        }
        set {
            withMutation(keyPath: \.reminderMinute) {
                storedReminderMinute = newValue
            }
        }
    }

    init(core: TaskCore? = nil) {
        let nowKey = Dates.today
        let resolved: TaskCore?
        var startupError: String?
        if let core {
            resolved = core
        } else {
            do {
                resolved = try TaskCore()
            } catch {
                resolved = nil
                startupError = error.localizedDescription
            }
        }
        self.core = resolved
        self.today = nowKey
        self.selected = nowKey
        self.actionError = startupError
        reload()
    }

    func refreshToday() {
        let newToday = Dates.today
        guard newToday != today else { return }
        let wasFollowingToday = selected == today
        today = newToday
        if wasFollowingToday {
            selected = newToday
        }
        reload()
    }

    func select(_ day: String) {
        guard Dates.isValidDate(day) else {
            dayError = "تاریخ نامعتبر است"
            return
        }
        selected = day
        loadDay()
    }

    func addTask(title: String, type: TaskType, weekdays: [Int] = []) {
        guard let core else {
            actionError = "پایگاه داده در دسترس نیست"
            return
        }
        actionError = nil
        do {
            try core.createTask(title: title, type: type, date: selected, weekdays: weekdays)
            notifySuccess()
            reload()
        } catch {
            actionError = error.localizedDescription
        }
    }

    func toggle(_ task: TaskItem) {
        guard let core else {
            actionError = "پایگاه داده در دسترس نیست"
            return
        }
        actionError = nil
        do {
            _ = try core.toggleCompletion(taskId: task.id, date: selected)
            impact(.light)
            reload()
        } catch {
            actionError = error.localizedDescription
        }
    }

    func delete(_ task: TaskItem, scope: DeleteScope) {
        guard let core else {
            actionError = "پایگاه داده در دسترس نیست"
            return
        }
        actionError = nil
        do {
            try core.deleteTask(taskId: task.id, date: selected, scope: scope)
            impact(.medium)
            reload()
        } catch {
            actionError = error.localizedDescription
        }
    }

    func rename(_ task: TaskItem, title: String) {
        guard let core else {
            actionError = "پایگاه داده در دسترس نیست"
            return
        }
        actionError = nil
        do {
            try core.updateTitle(taskId: task.id, title: title)
            notifySuccess()
            reload()
        } catch {
            actionError = error.localizedDescription
        }
    }

    func setIntensityMode(_ mode: IntensityMode) {
        intensityMode = mode
    }

    func setFixedMax(_ value: Int) {
        fixedMax = min(max(value, 1), 1_000_000)
    }

    func setReminderEnabled(_ enabled: Bool) {
        reminderEnabled = enabled
        if !enabled {
            reminderPermissionDenied = false
        }
        Task {
            await applyReminder(enabled: enabled)
        }
    }

    func setReminderTime(hour: Int, minute: Int) {
        let newHour = min(max(hour, 0), 23)
        let newMinute = min(max(minute, 0), 59)
        let changed = reminderHour != newHour || reminderMinute != newMinute
        reminderHour = newHour
        reminderMinute = newMinute
        guard reminderEnabled, changed else { return }
        Task {
            await applyReminder(enabled: true)
        }
    }

    private func applyReminder(enabled: Bool) async {
        guard enabled else {
            await ReminderScheduler.cancel()
            return
        }
        let granted = await ReminderScheduler.requestAuthorization()
        reminderPermissionDenied = !granted
        if granted {
            await ReminderScheduler.schedule(hour: reminderHour, minute: reminderMinute)
        } else {
            await ReminderScheduler.cancel()
        }
    }

    func searchTasks(_ query: String) -> [TaskSearchGroup] {
        guard let core else { return [] }
        do {
            return try core.searchTasks(query: query)
        } catch {
            return []
        }
    }

    func exportBackupData() -> Result<Data, Error> {
        guard let core else {
            return .failure(BackupError("پایگاه داده در دسترس نیست"))
        }
        do {
            return .success(try core.exportBackup())
        } catch {
            return .failure(error)
        }
    }

    func decodeBackup(_ data: Data) -> Result<TaskBackup, Error> {
        guard let core else {
            return .failure(BackupError("پایگاه داده در دسترس نیست"))
        }
        do {
            return .success(try core.decodeBackup(from: data))
        } catch {
            return .failure(error)
        }
    }

    func applyBackup(_ backup: TaskBackup, mode: BackupImportMode) -> Result<BackupImportResult, Error> {
        guard let core else {
            return .failure(BackupError("پایگاه داده در دسترس نیست"))
        }
        do {
            let result = try core.importBackup(backup, mode: mode)
            notifySuccess()
            reload()
            return .success(result)
        } catch {
            return .failure(error)
        }
    }

    func dayStats(from: String, to: String) -> [DayStats] {
        guard let core else { return [] }
        return core.stats(from: from, to: to)
    }

    func clearErrors() {
        actionError = nil
        dayError = nil
    }

    // MARK: - Private

    private func reload() {
        loadDay()
        reloadStats()
    }

    private func loadDay() {
        dayError = nil
        guard let core else {
            tasks = []
            return
        }
        do {
            tasks = try core.tasks(for: selected)
        } catch {
            tasks = []
            dayError = error.localizedDescription
        }
    }

    private func reloadStats() {
        guard let core else {
            stats = []
            summary = .zero
            return
        }
        let range = Dates.rangeFor(today: today)
        stats = core.stats(from: range.start, to: range.end)
        summary = summarizeStats(stats, today: today)
    }

    private func notifySuccess() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }

    private func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
}
