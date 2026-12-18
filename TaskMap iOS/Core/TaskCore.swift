import Foundation

enum TaskType: String, CaseIterable {
    case once
    case daily
    case weekly
}

struct TaskItem: Identifiable, Equatable {
    let id: Int64
    let title: String
    let type: TaskType
    let done: Bool
    let version: Int
}

enum DeleteScope {
    case today
    case all
}

struct ToggleResult: Equatable {
    let done: Bool
    let version: Int
}

struct SetCompletionResult: Equatable {
    let done: Bool
    let version: Int
    let changed: Bool
}

struct InvalidInputError: LocalizedError, Equatable {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

struct TaskNotFoundError: LocalizedError, Equatable {
    var errorDescription: String? { "تسک پیدا نشد" }
}

struct TaskNotOnDateError: LocalizedError, Equatable {
    var errorDescription: String? { "این تسک در این روز قابل‌اعمال نیست" }
}

struct VersionConflictError: LocalizedError, Equatable {
    var errorDescription: String? { "این تسک هم‌زمان در جای دیگری تغییر کرده است" }
}

struct TaskSearchResult: Identifiable, Equatable {
    let taskId: Int64
    let title: String
    let type: TaskType
    let date: String
    let done: Bool

    var id: String { "\(taskId)-\(date)" }
}

struct TaskSearchGroup: Identifiable, Equatable {
    let date: String
    let results: [TaskSearchResult]

    var id: String { date }
}

final class TaskCore {
    let db: Database

    private static let taskColumns = "SELECT id, title, type, start_date, end_date, weekdays FROM tasks WHERE id = ?;"
    private static let tasksForDateSQL = """
    SELECT t.id, t.title, t.type,
           EXISTS(SELECT 1 FROM task_completions c WHERE c.task_id = t.id AND c.date = ?1),
           COALESCE((SELECT e.version FROM task_events e WHERE e.task_id = t.id AND e.date = ?1), 0)
    FROM tasks t
    WHERE ((t.type = 'once' AND t.start_date = ?1)
        OR (t.type = 'daily' AND t.start_date <= ?1 AND (t.end_date IS NULL OR t.end_date > ?1))
        OR (t.type = 'weekly' AND t.start_date <= ?1 AND (t.end_date IS NULL OR t.end_date > ?1)
            AND instr(',' || COALESCE(t.weekdays, '') || ',', ',' || ?2 || ',') > 0))
      AND NOT EXISTS (SELECT 1 FROM task_exclusions x WHERE x.task_id = t.id AND x.date = ?1)
    ORDER BY t.id;
    """

    private struct TaskRecord {
        let id: Int64
        let title: String
        let type: TaskType
        let startDate: String
        let endDate: String?
        let weekdays: Set<Int>
    }

    init(db: Database) {
        self.db = db
    }

    convenience init(path: String) throws {
        let database = try Database(path: path)
        self.init(db: database)
    }

    convenience init() throws {
        let url = try Database.defaultURL()
        let database = try Database(path: url.path)
        self.init(db: database)
    }

    // MARK: - Reads

    func tasks(for date: String) throws -> [TaskItem] {
        guard Dates.isValidDate(date) else {
            throw InvalidInputError("تاریخ نامعتبر است")
        }
        let statement = try db.prepare(Self.tasksForDateSQL)
        try statement.bind([
            .text(date),
            .text(String(Dates.weekdayIndex(date)))
        ])
        var items: [TaskItem] = []
        while try statement.step() {
            let rawType = statement.text(2) ?? ""
            guard let type = TaskType(rawValue: rawType) else { continue }
            items.append(
                TaskItem(
                    id: statement.int(0),
                    title: statement.text(1) ?? "",
                    type: type,
                    done: statement.int(3) != 0,
                    version: Int(statement.int(4))
                )
            )
        }
        return items
    }

    func searchTasks(query: String) throws -> [TaskSearchGroup] {
        let needle = Self.normalizedSearchText(query)
        guard !needle.isEmpty else { return [] }
        let today = Dates.today
        let statement = try db.prepare(
            "SELECT id, title, type, start_date, end_date, weekdays FROM tasks ORDER BY id;"
        )
        var results: [TaskSearchResult] = []
        while try statement.step() {
            let taskId = statement.int(0)
            let title = statement.text(1) ?? ""
            guard Self.normalizedSearchText(title).contains(needle) else { continue }
            let rawType = statement.text(2) ?? ""
            let type = TaskType(rawValue: rawType) ?? .once
            let startDate = statement.text(3) ?? ""
            guard Dates.isValidDate(startDate) else { continue }
            let endDate = statement.text(4)

            if type == .once {
                let done = try isCompleted(taskId: taskId, date: startDate)
                results.append(
                    TaskSearchResult(
                        taskId: taskId,
                        title: title,
                        type: type,
                        date: startDate,
                        done: done
                    )
                )
                continue
            }

            let weekdays = type == .weekly ? Set(Self.parseWeekdays(statement.text(5))) : []
            if type == .weekly, weekdays.isEmpty { continue }
            let matchesDay: (String) -> Bool = { date in
                type == .daily || weekdays.contains(Dates.weekdayIndex(date))
            }
            let excluded = try exclusionDates(taskId: taskId)

            if startDate > today {
                let limitDate: String? = endDate.flatMap {
                    Dates.isValidDate($0) ? $0 : nil
                }
                var cursor = startDate
                var found: String?
                while true {
                    if let limitDate, cursor >= limitDate {
                        break
                    }
                    if matchesDay(cursor), !excluded.contains(cursor) {
                        found = cursor
                        break
                    }
                    cursor = Dates.addDays(cursor, 1)
                }
                if let date = found {
                    let done = try isCompleted(taskId: taskId, date: date)
                    results.append(
                        TaskSearchResult(
                            taskId: taskId,
                            title: title,
                            type: type,
                            date: date,
                            done: done
                        )
                    )
                }
                continue
            }

            var lastDate = today
            if let endDate, Dates.isValidDate(endDate), endDate <= today {
                lastDate = Dates.addDays(endDate, -1)
            }
            guard startDate <= lastDate else { continue }
            let completions = try completionDates(taskId: taskId)
            var cursor = startDate
            while cursor <= lastDate {
                if matchesDay(cursor), !excluded.contains(cursor) {
                    results.append(
                        TaskSearchResult(
                            taskId: taskId,
                            title: title,
                            type: type,
                            date: cursor,
                            done: completions.contains(cursor)
                        )
                    )
                }
                if cursor == lastDate { break }
                cursor = Dates.addDays(cursor, 1)
            }
        }

        let grouped = Dictionary(grouping: results, by: { $0.date })
        return grouped.keys.sorted(by: >).map { date in
            TaskSearchGroup(
                date: date,
                results: grouped[date, default: []].sorted { $0.taskId < $1.taskId }
            )
        }
    }

    // MARK: - Writes

    @discardableResult
    func createTask(
        title: String,
        type: TaskType,
        date: String,
        weekdays: [Int] = []
    ) throws -> TaskItem {
        try createTask(title: title, typeRaw: type.rawValue, date: date, weekdays: weekdays)
    }

    @discardableResult
    func createTask(
        title: String,
        type: String,
        date: String,
        weekdays: [Int] = []
    ) throws -> TaskItem {
        try createTask(title: title, typeRaw: type, date: date, weekdays: weekdays)
    }

    private func createTask(
        title: String,
        typeRaw: String,
        date: String,
        weekdays: [Int]
    ) throws -> TaskItem {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= 200 else {
            throw InvalidInputError("عنوان تسک نامعتبر است")
        }
        guard let type = TaskType(rawValue: typeRaw) else {
            throw InvalidInputError("نوع تسک نامعتبر است")
        }
        guard Dates.isValidDate(date) else {
            throw InvalidInputError("تاریخ نامعتبر است")
        }
        let startDate: String
        let weekdaysValue: String?
        switch type {
        case .once:
            startDate = date
            weekdaysValue = nil
        case .daily:
            startDate = Dates.dailyStartDate(selected: date, today: Dates.today)
            weekdaysValue = nil
        case .weekly:
            let normalized = Self.normalizedWeekdays(weekdays)
            guard !normalized.isEmpty else {
                throw InvalidInputError("روزهای هفته نامعتبر است")
            }
            startDate = Dates.dailyStartDate(selected: date, today: Dates.today)
            weekdaysValue = normalized.map(String.init).joined(separator: ",")
        }

        return try db.transaction {
            _ = try db.run(
                "INSERT INTO tasks (title, type, start_date, weekdays) VALUES (?, ?, ?, ?);",
                [
                    .text(cleaned),
                    .text(type.rawValue),
                    .text(startDate),
                    weekdaysValue.map { SQLValue.text($0) } ?? .null
                ]
            )
            let id = db.lastInsertRowID
            return TaskItem(id: id, title: cleaned, type: type, done: false, version: 0)
        }
    }

    @discardableResult
    func toggleCompletion(taskId: Int64, date: String) throws -> ToggleResult {
        guard Dates.isValidDate(date) else {
            throw InvalidInputError("تاریخ نامعتبر است")
        }
        return try db.transaction {
            guard let record = try taskRecord(id: taskId) else {
                throw TaskNotFoundError()
            }
            let excluded = try isExcluded(taskId: taskId, date: date)
            guard isApplicable(record, on: date), !excluded else {
                throw TaskNotOnDateError()
            }
            let completed = try isCompleted(taskId: taskId, date: date)
            let newDone = !completed
            if newDone {
                _ = try db.run(
                    "INSERT OR IGNORE INTO task_completions (task_id, date) VALUES (?, ?);",
                    [.int(taskId), .text(date)]
                )
            } else {
                _ = try db.run(
                    "DELETE FROM task_completions WHERE task_id = ? AND date = ?;",
                    [.int(taskId), .text(date)]
                )
            }
            let version = try bumpVersion(taskId: taskId, date: date)
            return ToggleResult(done: newDone, version: version)
        }
    }

    @discardableResult
    func setCompletion(
        taskId: Int64,
        date: String,
        done: Bool,
        expectedVersion: Int? = nil
    ) throws -> SetCompletionResult {
        guard Dates.isValidDate(date) else {
            throw InvalidInputError("تاریخ نامعتبر است")
        }
        return try db.transaction {
            guard let record = try taskRecord(id: taskId) else {
                throw TaskNotFoundError()
            }
            let excluded = try isExcluded(taskId: taskId, date: date)
            guard isApplicable(record, on: date), !excluded else {
                throw TaskNotOnDateError()
            }
            let version = try currentVersion(taskId: taskId, date: date)
            if let expectedVersion, expectedVersion != version {
                throw VersionConflictError()
            }
            let completed = try isCompleted(taskId: taskId, date: date)
            if completed == done {
                return SetCompletionResult(done: done, version: version, changed: false)
            }
            if done {
                _ = try db.run(
                    "INSERT OR IGNORE INTO task_completions (task_id, date) VALUES (?, ?);",
                    [.int(taskId), .text(date)]
                )
            } else {
                _ = try db.run(
                    "DELETE FROM task_completions WHERE task_id = ? AND date = ?;",
                    [.int(taskId), .text(date)]
                )
            }
            let newVersion = try bumpVersion(taskId: taskId, date: date)
            return SetCompletionResult(done: done, version: newVersion, changed: true)
        }
    }

    func updateTitle(taskId: Int64, title: String) throws {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= 200 else {
            throw InvalidInputError("عنوان تسک نامعتبر است")
        }
        try db.transaction {
            guard try taskRecord(id: taskId) != nil else {
                throw TaskNotFoundError()
            }
            _ = try db.run(
                "UPDATE tasks SET title = ? WHERE id = ?;",
                [.text(cleaned), .int(taskId)]
            )
        }
    }

    func deleteTask(taskId: Int64, date: String, scope: DeleteScope) throws {
        guard Dates.isValidDate(date) else {
            throw InvalidInputError("تاریخ نامعتبر است")
        }
        try db.transaction {
            guard let record = try taskRecord(id: taskId) else {
                throw TaskNotFoundError()
            }
            switch record.type {
            case .once:
                guard record.startDate == date else {
                    throw TaskNotOnDateError()
                }
                _ = try db.run("DELETE FROM tasks WHERE id = ?;", [.int(taskId)])
            case .daily, .weekly:
                let excluded = try isExcluded(taskId: taskId, date: date)
                guard isApplicable(record, on: date), !excluded else {
                    throw TaskNotOnDateError()
                }
                switch scope {
                case .today:
                    _ = try db.run(
                        "INSERT OR IGNORE INTO task_exclusions (task_id, date) VALUES (?, ?);",
                        [.int(taskId), .text(date)]
                    )
                    _ = try db.run(
                        "DELETE FROM task_completions WHERE task_id = ? AND date = ?;",
                        [.int(taskId), .text(date)]
                    )
                    _ = try db.run(
                        "DELETE FROM task_events WHERE task_id = ? AND date = ?;",
                        [.int(taskId), .text(date)]
                    )
                case .all:
                    if date == record.startDate {
                        _ = try db.run("DELETE FROM tasks WHERE id = ?;", [.int(taskId)])
                    } else {
                        _ = try db.run(
                            "UPDATE tasks SET end_date = ? WHERE id = ?;",
                            [.text(date), .int(taskId)]
                        )
                        _ = try db.run(
                            "DELETE FROM task_completions WHERE task_id = ? AND date >= ?;",
                            [.int(taskId), .text(date)]
                        )
                        _ = try db.run(
                            "DELETE FROM task_exclusions WHERE task_id = ? AND date >= ?;",
                            [.int(taskId), .text(date)]
                        )
                        _ = try db.run(
                            "DELETE FROM task_events WHERE task_id = ? AND date >= ?;",
                            [.int(taskId), .text(date)]
                        )
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func taskRecord(id: Int64) throws -> TaskRecord? {
        let statement = try db.prepare(Self.taskColumns)
        try statement.bind([.int(id)])
        guard try statement.step() else { return nil }
        let rawType = statement.text(2) ?? ""
        let type = TaskType(rawValue: rawType) ?? .once
        let weekdays = type == .weekly ? Set(Self.parseWeekdays(statement.text(5))) : []
        return TaskRecord(
            id: statement.int(0),
            title: statement.text(1) ?? "",
            type: type,
            startDate: statement.text(3) ?? "",
            endDate: statement.text(4),
            weekdays: weekdays
        )
    }

    private func isApplicable(_ record: TaskRecord, on date: String) -> Bool {
        switch record.type {
        case .once:
            return record.startDate == date
        case .daily:
            guard record.startDate <= date else { return false }
            if let endDate = record.endDate, endDate <= date {
                return false
            }
            return true
        case .weekly:
            guard record.startDate <= date else { return false }
            if let endDate = record.endDate, endDate <= date {
                return false
            }
            return record.weekdays.contains(Dates.weekdayIndex(date))
        }
    }

    static func parseWeekdays(_ value: String?) -> [Int] {
        guard let value, !value.isEmpty else { return [] }
        let parsed = value
            .split(separator: ",")
            .compactMap { Int($0) }
            .filter { (0...6).contains($0) }
        return Array(Set(parsed)).sorted()
    }

    static func normalizedWeekdays(_ weekdays: [Int]) -> [Int] {
        guard weekdays.allSatisfy({ (0...6).contains($0) }) else { return [] }
        return Array(Set(weekdays)).sorted()
    }

    private func isExcluded(taskId: Int64, date: String) throws -> Bool {
        let statement = try db.prepare(
            "SELECT 1 FROM task_exclusions WHERE task_id = ? AND date = ? LIMIT 1;"
        )
        try statement.bind([.int(taskId), .text(date)])
        return try statement.step()
    }

    private func isCompleted(taskId: Int64, date: String) throws -> Bool {
        let statement = try db.prepare(
            "SELECT 1 FROM task_completions WHERE task_id = ? AND date = ? LIMIT 1;"
        )
        try statement.bind([.int(taskId), .text(date)])
        return try statement.step()
    }

    private func completionDates(taskId: Int64) throws -> Set<String> {
        let statement = try db.prepare(
            "SELECT date FROM task_completions WHERE task_id = ?;"
        )
        try statement.bind([.int(taskId)])
        var dates = Set<String>()
        while try statement.step() {
            if let date = statement.text(0) {
                dates.insert(date)
            }
        }
        return dates
    }

    private func exclusionDates(taskId: Int64) throws -> Set<String> {
        let statement = try db.prepare(
            "SELECT date FROM task_exclusions WHERE task_id = ?;"
        )
        try statement.bind([.int(taskId)])
        var dates = Set<String>()
        while try statement.step() {
            if let date = statement.text(0) {
                dates.insert(date)
            }
        }
        return dates
    }

    private static let searchWhitespace = CharacterSet.whitespacesAndNewlines

    private static func normalizedSearchText(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for character in text {
            switch character {
            case "ي", "ى":
                result.append("ی")
            case "ك":
                result.append("ک")
            default:
                if character.unicodeScalars.allSatisfy({ searchWhitespace.contains($0) }) {
                    continue
                }
                result.append(character)
            }
        }
        return result.lowercased()
    }

    private func currentVersion(taskId: Int64, date: String) throws -> Int {
        let statement = try db.prepare(
            "SELECT version FROM task_events WHERE task_id = ? AND date = ?;"
        )
        try statement.bind([.int(taskId), .text(date)])
        guard try statement.step() else { return 0 }
        return Int(statement.int(0))
    }

    private func bumpVersion(taskId: Int64, date: String) throws -> Int {
        _ = try db.run(
            "INSERT OR IGNORE INTO task_events (task_id, date, version) VALUES (?, ?, 0);",
            [.int(taskId), .text(date)]
        )
        _ = try db.run(
            "UPDATE task_events SET version = version + 1 WHERE task_id = ? AND date = ?;",
            [.int(taskId), .text(date)]
        )
        return try currentVersion(taskId: taskId, date: date)
    }
}
