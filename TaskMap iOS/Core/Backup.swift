import Foundation

enum BackupImportMode: Equatable {
    case replace
    case merge
}

struct BackupError: LocalizedError, Equatable {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

struct TaskBackupTask: Codable, Equatable {
    let title: String
    let type: String
    let startDate: String
    let endDate: String?
    let completions: [String]
    let exclusions: [String]
    var weekdays: [Int]? = nil
}

struct TaskBackup: Codable, Equatable {
    static let currentVersion = 1

    let version: Int
    let tasks: [TaskBackupTask]
}

struct BackupImportResult: Equatable {
    let addedTasks: Int
    let mergedTasks: Int
    let addedCompletions: Int
    let addedExclusions: Int
}

extension TaskCore {
    func makeBackup() throws -> TaskBackup {
        let taskStatement = try db.prepare(
            "SELECT id, title, type, start_date, end_date, weekdays FROM tasks ORDER BY id;"
        )
        let completionStatement = try db.prepare(
            "SELECT date FROM task_completions WHERE task_id = ? ORDER BY date;"
        )
        let exclusionStatement = try db.prepare(
            "SELECT date FROM task_exclusions WHERE task_id = ? ORDER BY date;"
        )
        var tasks: [TaskBackupTask] = []
        while try taskStatement.step() {
            let taskId = taskStatement.int(0)
            let title = taskStatement.text(1) ?? ""
            let type = taskStatement.text(2) ?? TaskType.once.rawValue
            let startDate = taskStatement.text(3) ?? ""
            let endDate = taskStatement.text(4)
            let weekdays = type == TaskType.weekly.rawValue
                ? TaskCore.parseWeekdays(taskStatement.text(5))
                : nil

            try completionStatement.bind([.int(taskId)])
            var completions: [String] = []
            while try completionStatement.step() {
                if let date = completionStatement.text(0) {
                    completions.append(date)
                }
            }

            try exclusionStatement.bind([.int(taskId)])
            var exclusions: [String] = []
            while try exclusionStatement.step() {
                if let date = exclusionStatement.text(0) {
                    exclusions.append(date)
                }
            }

            tasks.append(
                TaskBackupTask(
                    title: title,
                    type: type,
                    startDate: startDate,
                    endDate: endDate,
                    completions: completions,
                    exclusions: exclusions,
                    weekdays: weekdays
                )
            )
        }
        return TaskBackup(version: TaskBackup.currentVersion, tasks: tasks)
    }

    func exportBackup() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(makeBackup())
    }

    func decodeBackup(from data: Data) throws -> TaskBackup {
        let backup: TaskBackup
        do {
            backup = try JSONDecoder().decode(TaskBackup.self, from: data)
        } catch {
            throw BackupError("فایل پشتیبان معتبر نیست")
        }
        try validateBackup(backup)
        return backup
    }

    func importBackup(from data: Data, mode: BackupImportMode) throws -> BackupImportResult {
        let backup = try decodeBackup(from: data)
        return try importBackup(backup, mode: mode)
    }

    func importBackup(_ backup: TaskBackup, mode: BackupImportMode) throws -> BackupImportResult {
        try validateBackup(backup)
        return try db.transaction {
            if mode == .replace {
                _ = try db.run("DELETE FROM tasks;")
            }
            var addedTasks = 0
            var mergedTasks = 0
            var addedCompletions = 0
            var addedExclusions = 0

            for task in backup.tasks {
                let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let taskId: Int64
                if mode == .merge, let existingId = try existingTaskId(for: task, title: title) {
                    taskId = existingId
                    mergedTasks += 1
                } else {
                    _ = try db.run(
                        "INSERT INTO tasks (title, type, start_date, end_date, weekdays) VALUES (?, ?, ?, ?, ?);",
                        [
                            .text(title),
                            .text(task.type),
                            .text(task.startDate),
                            task.endDate.map { SQLValue.text($0) } ?? .null,
                            weekdaysValue(for: task)
                        ]
                    )
                    taskId = db.lastInsertRowID
                    addedTasks += 1
                }

                for date in task.completions {
                    addedCompletions += try db.run(
                        "INSERT OR IGNORE INTO task_completions (task_id, date) VALUES (?, ?);",
                        [.int(taskId), .text(date)]
                    )
                }
                for date in task.exclusions {
                    addedExclusions += try db.run(
                        "INSERT OR IGNORE INTO task_exclusions (task_id, date) VALUES (?, ?);",
                        [.int(taskId), .text(date)]
                    )
                }
            }

            return BackupImportResult(
                addedTasks: addedTasks,
                mergedTasks: mergedTasks,
                addedCompletions: addedCompletions,
                addedExclusions: addedExclusions
            )
        }
    }

    private func validateBackup(_ backup: TaskBackup) throws {
        guard backup.version == TaskBackup.currentVersion else {
            throw BackupError("نسخهٔ فایل پشتیبان پشتیبانی نمی‌شود")
        }
        for task in backup.tasks {
            let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.count <= 200 else {
                throw InvalidInputError("عنوان تسک نامعتبر است")
            }
            guard let type = TaskType(rawValue: task.type) else {
                throw InvalidInputError("نوع تسک نامعتبر است")
            }
            guard Dates.isValidDate(task.startDate) else {
                throw InvalidInputError("تاریخ نامعتبر است")
            }
            if let endDate = task.endDate {
                guard Dates.isValidDate(endDate) else {
                    throw InvalidInputError("تاریخ نامعتبر است")
                }
                if type == .daily || type == .weekly, endDate <= task.startDate {
                    throw InvalidInputError("تاریخ نامعتبر است")
                }
            }
            if type == .weekly {
                guard let days = task.weekdays, !days.isEmpty,
                      days.allSatisfy({ (0...6).contains($0) }) else {
                    throw InvalidInputError("روزهای هفته نامعتبر است")
                }
            }
            for date in task.completions where !Dates.isValidDate(date) {
                throw InvalidInputError("تاریخ نامعتبر است")
            }
            for date in task.exclusions where !Dates.isValidDate(date) {
                throw InvalidInputError("تاریخ نامعتبر است")
            }
        }
    }

    private func existingTaskId(for task: TaskBackupTask, title: String) throws -> Int64? {
        let statement = try db.prepare(
            "SELECT id FROM tasks WHERE title = ? AND type = ? AND start_date = ? AND end_date IS ? AND weekdays IS ? ORDER BY id LIMIT 1;"
        )
        try statement.bind([
            .text(title),
            .text(task.type),
            .text(task.startDate),
            task.endDate.map { SQLValue.text($0) } ?? .null,
            weekdaysValue(for: task)
        ])
        guard try statement.step() else { return nil }
        return statement.int(0)
    }

    private func weekdaysValue(for task: TaskBackupTask) -> SQLValue {
        guard task.type == TaskType.weekly.rawValue, let days = task.weekdays else {
            return .null
        }
        let normalized = TaskCore.normalizedWeekdays(days)
        guard !normalized.isEmpty else { return .null }
        return .text(normalized.map(String.init).joined(separator: ","))
    }
}
