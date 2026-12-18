import Foundation

private var failures = 0

private func check(
    _ condition: @autoclosure () -> Bool,
    _ name: String,
    file: StaticString = #file,
    line: UInt = #line
) {
    if condition() {
        print("PASS: \(name)")
    } else {
        failures += 1
        print("FAIL: \(name) [\(file):\(line)]")
    }
}

private func checkEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ name: String,
    file: StaticString = #file,
    line: UInt = #line
) {
    if actual == expected {
        print("PASS: \(name)")
    } else {
        failures += 1
        print("FAIL: \(name) — got \(actual), expected \(expected) [\(file):\(line)]")
    }
}

private func expectThrows<E: Error & Equatable>(
    _ expected: E,
    _ name: String,
    file: StaticString = #file,
    line: UInt = #line,
    _ body: () throws -> Void
) {
    do {
        try body()
        failures += 1
        print("FAIL: \(name) — no error thrown [\(file):\(line)]")
    } catch let error as E {
        if error == expected {
            print("PASS: \(name)")
        } else {
            failures += 1
            print("FAIL: \(name) — got \(error), expected \(expected) [\(file):\(line)]")
        }
    } catch {
        failures += 1
        print("FAIL: \(name) — unexpected error \(error) [\(file):\(line)]")
    }
}

private func makeTemporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("taskmap-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

private func withTemporaryCore(_ body: (TaskCore) throws -> Void) throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let core = try TaskCore(path: directory.appendingPathComponent("taskmap.sqlite").path)
    try body(core)
}

@main
struct TaskMapTests {
    static func main() {
        do {
            try runAll()
        } catch {
            print("FAIL: unexpected error: \(error)")
            exit(1)
        }
        if failures > 0 {
            print("\(failures) check(s) failed.")
            exit(1)
        }
        print("All checks passed.")
        exit(0)
    }

    static func runAll() throws {
        testDates()
        testSummarize()
        try withTemporaryCore { try testSchema($0) }
        try withTemporaryCore { try testValidation($0) }
        try withTemporaryCore { try testOnceFlow($0) }
        try withTemporaryCore { try testDailyFlow($0) }
        try withTemporaryCore { try testTitleAndVersion($0) }
        try withTemporaryCore { try testStats($0) }
        try withTemporaryCore { try testSearch($0) }
        try withTemporaryCore { try testBackup($0) }
        try withTemporaryCore { try testWeeklyFlow($0) }
        try testPersistence()
    }

    // MARK: - Dates

    static func testDates() {
        check(Dates.isValidDate("2024-02-29"), "isValidDate leap day")
        check(!Dates.isValidDate("2023-02-29"), "isValidDate rejects non-leap Feb 29")
        check(!Dates.isValidDate("2024-04-31"), "isValidDate rejects April 31")
        check(!Dates.isValidDate("2024-13-01"), "isValidDate rejects month 13")
        check(!Dates.isValidDate("2024-00-10"), "isValidDate rejects month 0")
        check(!Dates.isValidDate("2024-1-01"), "isValidDate rejects bad format")
        check(!Dates.isValidDate("۱۴۰۳-۰۵-۲۴"), "isValidDate rejects Persian digits")
        check(!Dates.isValidDate("2024-12-31T00:00"), "isValidDate rejects extra text")
        check(Dates.isValidDate("2024-12-31"), "isValidDate accepts end of year")

        checkEqual(Dates.addDays("2024-02-28", 1), "2024-02-29", "addDays enters leap day")
        checkEqual(Dates.addDays("2024-02-29", 1), "2024-03-01", "addDays leaves leap day")
        checkEqual(Dates.addDays("2024-03-01", -1), "2024-02-29", "addDays goes back into leap day")
        checkEqual(Dates.addDays("2024-12-31", 1), "2025-01-01", "addDays crosses year boundary")
        checkEqual(Dates.addDays("2024-08-17", 0), "2024-08-17", "addDays zero keeps date")

        checkEqual(Dates.countDaysInclusive(from: "2024-08-17", to: "2024-08-17"), 1, "countDaysInclusive same day")
        checkEqual(Dates.countDaysInclusive(from: "2024-08-17", to: "2024-08-19"), 3, "countDaysInclusive three days")
        checkEqual(Dates.countDaysInclusive(from: "2024-08-19", to: "2024-08-17"), 0, "countDaysInclusive reversed")

        checkEqual(Dates.weekdayIndex("2024-08-17"), 0, "weekdayIndex Saturday is 0")
        checkEqual(Dates.weekdayIndex("2024-08-18"), 1, "weekdayIndex Sunday is 1")
        checkEqual(Dates.weekdayIndex("2024-08-14"), 4, "weekdayIndex Wednesday is 4")
        checkEqual(Dates.weekdayIndex("2024-08-16"), 6, "weekdayIndex Friday is 6")

        let range = Dates.rangeFor(today: "2024-08-17")
        checkEqual(range.start, "2023-08-19", "rangeFor starts 52 weeks back on Saturday")
        checkEqual(range.end, "2024-08-23", "rangeFor ends on Friday of current week")
        checkEqual(Dates.countDaysInclusive(from: range.start, to: range.end), 371, "rangeFor covers 53 weeks")
        checkEqual(Dates.weekdayIndex(range.start), 0, "rangeFor starts on Saturday")
        checkEqual(
            Dates.addDays(range.start, 52 * 7 + Dates.weekdayIndex("2024-08-17")),
            "2024-08-17",
            "today sits in the last column"
        )
        let midRange = Dates.rangeFor(today: "2024-08-14")
        checkEqual(Dates.weekdayIndex(midRange.start), 0, "rangeFor mid-week starts on Saturday")
        checkEqual(Dates.addDays(midRange.start, 52 * 7 + 4), "2024-08-14", "weekday column matches weekday index")

        checkEqual(
            Dates.dailyStartDate(selected: "2024-08-10", today: "2024-08-17"),
            "2024-08-17",
            "dailyStartDate past uses today"
        )
        checkEqual(
            Dates.dailyStartDate(selected: "2024-08-17", today: "2024-08-17"),
            "2024-08-17",
            "dailyStartDate today stays today"
        )
        checkEqual(
            Dates.dailyStartDate(selected: "2024-09-01", today: "2024-08-17"),
            "2024-09-01",
            "dailyStartDate future uses selected"
        )

        checkEqual(Dates.formatFull("2024-08-14"), "چهارشنبه ۲۴ مرداد ۱۴۰۳", "formatFull matches example")
        checkEqual(Dates.formatMonth("2024-08-14"), "مرداد", "formatMonth")
        checkEqual(Dates.persianMonthId("2024-08-14"), "1403-05", "persianMonthId")
        checkEqual(Dates.persianYearId("2024-08-14"), "1403", "persianYearId")
        checkEqual(Dates.formatFull("2024-03-20"), "چهارشنبه ۱ فروردین ۱۴۰۳", "formatFull Nowruz")

        checkEqual(Dates.fa(0), "۰", "fa zero")
        checkEqual(Dates.fa(1234567), "۱۲۳۴۵۶۷", "fa plain digits")
        checkEqual(Dates.fa(1234567, grouping: true), "۱٬۲۳۴٬۵۶۷", "fa grouping")
        checkEqual(Dates.fa(1000, grouping: true), "۱٬۰۰۰", "fa grouping 1000")
        checkEqual(Dates.fa(999, grouping: true), "۹۹۹", "fa grouping under 1000")
        checkEqual(Dates.fa(1403, grouping: false), "۱۴۰۳", "fa year without grouping")

        let yearMonth = Dates.persianYearMonth("2024-08-14")
        checkEqual(yearMonth?.year, 1403, "persianYearMonth reports Jalali year")
        checkEqual(yearMonth?.month, 5, "persianYearMonth reports Jalali month")

        let shiftedForward = Dates.shiftPersianMonth(year: 1403, month: 12, by: 1)
        checkEqual(shiftedForward.year, 1404, "shiftPersianMonth rolls the year forward")
        checkEqual(shiftedForward.month, 1, "shiftPersianMonth rolls to Farvardin")
        let shiftedBack = Dates.shiftPersianMonth(year: 1403, month: 1, by: -1)
        checkEqual(shiftedBack.year, 1402, "shiftPersianMonth rolls the year back")
        checkEqual(shiftedBack.month, 12, "shiftPersianMonth rolls back to Esfand")

        let mordad = Dates.persianMonthDays(year: 1403, month: 5)
        checkEqual(mordad?.first, "2024-07-22", "persianMonthDays finds the first day")
        checkEqual(mordad?.count, 31, "persianMonthDays counts Mordad days")
        checkEqual(Dates.persianMonthDays(year: 1402, month: 12)?.count, 29, "persianMonthDays handles non-leap Esfand")
        checkEqual(Dates.persianMonthDays(year: 1403, month: 12)?.count, 30, "persianMonthDays handles leap Esfand")
        check(Dates.persianMonthDays(year: 1403, month: 13) == nil, "persianMonthDays rejects month 13")
    }

    // MARK: - Summary

    static func testSummarize() {
        let today = "2024-08-17"
        let stats: [DayStats] = [
            DayStats(date: "2024-08-10", total: 0, done: 0),
            DayStats(date: "2024-08-12", total: 1, done: 1),
            DayStats(date: "2024-08-14", total: 2, done: 1),
            DayStats(date: "2024-08-15", total: 1, done: 1),
            DayStats(date: "2024-08-16", total: 3, done: 3),
            DayStats(date: "2024-08-17", total: 2, done: 1),
            DayStats(date: "2024-08-18", total: 1, done: 1)
        ]
        let summary = summarizeStats(stats, today: today)
        checkEqual(summary.streak, 2, "summarizeStats streak starts yesterday when today incomplete")
        checkEqual(summary.perfect, 3, "summarizeStats perfect excludes today incomplete and future")
        checkEqual(summary.activeDays, 5, "summarizeStats activeDays excludes future and zero-total")

        let perfectToday: [DayStats] = [
            DayStats(date: "2024-08-15", total: 1, done: 0),
            DayStats(date: "2024-08-16", total: 1, done: 1),
            DayStats(date: "2024-08-17", total: 2, done: 2)
        ]
        let perfectSummary = summarizeStats(perfectToday, today: today)
        checkEqual(perfectSummary.streak, 2, "summarizeStats streak includes perfect today and yesterday")
        checkEqual(perfectSummary.perfect, 2, "summarizeStats perfect counts complete days")
        checkEqual(perfectSummary.activeDays, 3, "summarizeStats activeDays counts all active days")

        let gap: [DayStats] = [DayStats(date: "2024-08-17", total: 1, done: 1)]
        checkEqual(summarizeStats(gap, today: today).streak, 1, "summarizeStats streak stops at missing yesterday")
        checkEqual(summarizeStats([], today: today), ActivitySummary.zero, "summarizeStats empty")
    }

    // MARK: - Schema

    static func testSchema(_ core: TaskCore) throws {
        checkEqual(try core.db.userVersion(), 2, "user_version is migrated to 2")
        let taskColumns = try core.db.query("PRAGMA table_info(tasks);") { $0.text(1) ?? "" }
        check(taskColumns.contains("weekdays"), "tasks table has weekdays column")
        let tables = try core.db.query(
            "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;"
        ) { $0.text(0) ?? "" }
        check(tables.contains("tasks"), "tasks table exists")
        check(tables.contains("task_completions"), "task_completions table exists")
        check(tables.contains("task_exclusions"), "task_exclusions table exists")
        check(tables.contains("task_events"), "task_events table exists")
        let indexes = try core.db.query(
            "SELECT name FROM sqlite_master WHERE type = 'index' ORDER BY name;"
        ) { $0.text(0) ?? "" }
        check(indexes.contains("completions_date_idx"), "completions_date_idx exists")
        check(indexes.contains("exclusions_date_idx"), "exclusions_date_idx exists")
        let foreignKeys = try core.db.query("PRAGMA foreign_keys;") { Int($0.int(0)) }
        checkEqual(foreignKeys.first, 1, "foreign keys pragma is on")
    }

    // MARK: - Validation

    static func testValidation(_ core: TaskCore) throws {
        let today = Dates.today
        expectThrows(InvalidInputError("عنوان تسک نامعتبر است"), "createTask rejects empty title") {
            _ = try core.createTask(title: "   ", type: .once, date: today)
        }
        expectThrows(InvalidInputError("عنوان تسک نامعتبر است"), "createTask rejects 201 characters") {
            _ = try core.createTask(title: String(repeating: "ا", count: 201), type: .once, date: today)
        }
        expectThrows(InvalidInputError("نوع تسک نامعتبر است"), "createTask rejects invalid type") {
            _ = try core.createTask(title: "خرید", type: "monthly", date: today)
        }
        expectThrows(InvalidInputError("روزهای هفته نامعتبر است"), "createTask rejects weekly without weekdays") {
            _ = try core.createTask(title: "خرید", type: .weekly, date: today)
        }
        expectThrows(InvalidInputError("روزهای هفته نامعتبر است"), "createTask rejects invalid weekday") {
            _ = try core.createTask(title: "خرید", type: .weekly, date: today, weekdays: [7])
        }
        expectThrows(InvalidInputError("نوع تسک نامعتبر است"), "createTask rejects empty type") {
            _ = try core.createTask(title: "خرید", type: "", date: today)
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "createTask rejects invalid date") {
            _ = try core.createTask(title: "خرید", type: .once, date: "2024-02-30")
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "tasks rejects invalid date") {
            _ = try core.tasks(for: "not-a-date")
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "toggle rejects invalid date") {
            _ = try core.toggleCompletion(taskId: 1, date: "2024-13-01")
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "delete rejects invalid date") {
            try core.deleteTask(taskId: 1, date: "2024-13-01", scope: .today)
        }
        expectThrows(TaskNotFoundError(), "toggle rejects missing task") {
            _ = try core.toggleCompletion(taskId: 999, date: today)
        }
        expectThrows(TaskNotFoundError(), "setCompletion rejects missing task") {
            _ = try core.setCompletion(taskId: 999, date: today, done: true, expectedVersion: nil)
        }
        expectThrows(TaskNotFoundError(), "updateTitle rejects missing task") {
            try core.updateTitle(taskId: 999, title: "عنوان")
        }
        expectThrows(TaskNotFoundError(), "delete rejects missing task") {
            try core.deleteTask(taskId: 999, date: today, scope: .today)
        }
        expectThrows(InvalidInputError("عنوان تسک نامعتبر است"), "updateTitle rejects blank title") {
            let task = try core.createTask(title: "تسک", type: .once, date: today)
            try core.updateTitle(taskId: task.id, title: " ")
        }
        expectThrows(InvalidInputError("عنوان تسک نامعتبر است"), "updateTitle rejects 201 characters") {
            let task = try core.createTask(title: "تسک دوم", type: .once, date: today)
            try core.updateTitle(taskId: task.id, title: String(repeating: "ت", count: 201))
        }
    }

    // MARK: - Once flow

    static func testOnceFlow(_ core: TaskCore) throws {
        let today = Dates.today
        let yesterday = Dates.addDays(today, -1)
        let tomorrow = Dates.addDays(today, 1)

        checkEqual(try core.tasks(for: today).count, 0, "no tasks initially")

        let task = try core.createTask(title: "  خرید نان  ", type: .once, date: today)
        checkEqual(task.title, "خرید نان", "createTask trims title")
        checkEqual(task.done, false, "new task is not done")
        checkEqual(task.version, 0, "new task version is 0")

        let listed = try core.tasks(for: today)
        checkEqual(listed.count, 1, "created once task is listed for its date")
        checkEqual(listed.first?.id, task.id, "listed task id matches")
        checkEqual(listed.first?.type, .once, "listed task type is once")
        checkEqual(try core.tasks(for: yesterday).count, 0, "once task is not listed on another day")
        checkEqual(try core.tasks(for: tomorrow).count, 0, "once task is not listed on next day")

        let toggled = try core.toggleCompletion(taskId: task.id, date: today)
        checkEqual(toggled.done, true, "toggle marks done")
        checkEqual(toggled.version, 1, "toggle bumps version")
        checkEqual(try core.tasks(for: today).first?.done, true, "task listed as done")
        checkEqual(try core.tasks(for: today).first?.version, 1, "task listed with version 1")

        let toggledBack = try core.toggleCompletion(taskId: task.id, date: today)
        checkEqual(toggledBack.done, false, "toggle again marks not done")
        checkEqual(toggledBack.version, 2, "second toggle bumps version")

        expectThrows(TaskNotOnDateError(), "toggle once task on another day") {
            _ = try core.toggleCompletion(taskId: task.id, date: yesterday)
        }

        let set1 = try core.setCompletion(taskId: task.id, date: today, done: true, expectedVersion: 2)
        checkEqual(
            set1,
            SetCompletionResult(done: true, version: 3, changed: true),
            "setCompletion changes state and version"
        )
        let set2 = try core.setCompletion(taskId: task.id, date: today, done: true, expectedVersion: 3)
        checkEqual(
            set2,
            SetCompletionResult(done: true, version: 3, changed: false),
            "setCompletion same value does not bump version"
        )
        expectThrows(VersionConflictError(), "setCompletion wrong expected version") {
            _ = try core.setCompletion(taskId: task.id, date: today, done: false, expectedVersion: 2)
        }
        let set3 = try core.setCompletion(taskId: task.id, date: today, done: false, expectedVersion: 3)
        checkEqual(
            set3,
            SetCompletionResult(done: false, version: 4, changed: true),
            "setCompletion reverts completion"
        )

        let longTitle = String(repeating: "ب", count: 200)
        let longTask = try core.createTask(title: longTitle, type: .once, date: today)
        checkEqual(longTask.title.count, 200, "title of 200 characters is allowed")

        expectThrows(TaskNotOnDateError(), "delete once task from wrong date") {
            try core.deleteTask(taskId: task.id, date: yesterday, scope: .today)
        }
        try core.deleteTask(taskId: task.id, date: today, scope: .today)
        let afterDelete = try core.tasks(for: today)
        checkEqual(afterDelete.count, 1, "deleted once task is removed and other remains")
        checkEqual(afterDelete.first?.id, longTask.id, "remaining task is the other one")
        expectThrows(TaskNotFoundError(), "toggle deleted task") {
            _ = try core.toggleCompletion(taskId: task.id, date: today)
        }
        try core.deleteTask(taskId: longTask.id, date: today, scope: .all)
        checkEqual(try core.tasks(for: today).count, 0, "all once tasks removed")
    }

    // MARK: - Daily flow

    static func testDailyFlow(_ core: TaskCore) throws {
        let today = Dates.today
        let yesterday = Dates.addDays(today, -1)
        let tomorrow = Dates.addDays(today, 1)
        let twoDaysLater = Dates.addDays(today, 2)

        let dailyFromPast = try core.createTask(title: "ورزش صبح", type: .daily, date: yesterday)
        checkEqual(try core.tasks(for: yesterday).count, 0, "daily task created for past does not show on that past day")
        let todayList = try core.tasks(for: today)
        checkEqual(todayList.count, 1, "daily task created for past starts today")
        checkEqual(todayList.first?.id, dailyFromPast.id, "daily task id matches")
        checkEqual(todayList.first?.type, .daily, "daily type reported")
        checkEqual(try core.tasks(for: tomorrow).count, 1, "daily task repeats tomorrow")

        expectThrows(TaskNotOnDateError(), "toggle daily before its start") {
            _ = try core.toggleCompletion(taskId: dailyFromPast.id, date: yesterday)
        }

        let toggled = try core.toggleCompletion(taskId: dailyFromPast.id, date: today)
        checkEqual(toggled.done, true, "toggle daily today")
        checkEqual(try core.tasks(for: today).first?.done, true, "daily done today")
        checkEqual(try core.tasks(for: tomorrow).first?.done, false, "daily not done tomorrow")

        try core.deleteTask(taskId: dailyFromPast.id, date: today, scope: .today)
        checkEqual(try core.tasks(for: today).count, 0, "daily excluded for today after delete today")
        let tomorrowList = try core.tasks(for: tomorrow)
        checkEqual(tomorrowList.count, 1, "daily still repeats tomorrow after delete today")
        checkEqual(tomorrowList.first?.done, false, "daily tomorrow done state untouched")
        expectThrows(TaskNotOnDateError(), "toggle excluded daily on that day") {
            _ = try core.toggleCompletion(taskId: dailyFromPast.id, date: today)
        }
        expectThrows(TaskNotOnDateError(), "delete daily today when already excluded") {
            try core.deleteTask(taskId: dailyFromPast.id, date: today, scope: .today)
        }
        let toggledTomorrow = try core.toggleCompletion(taskId: dailyFromPast.id, date: tomorrow)
        checkEqual(toggledTomorrow.done, true, "daily toggled tomorrow")

        try core.deleteTask(taskId: dailyFromPast.id, date: tomorrow, scope: .all)
        checkEqual(try core.tasks(for: tomorrow).count, 0, "daily ended at tomorrow after delete all from tomorrow")
        checkEqual(try core.tasks(for: twoDaysLater).count, 0, "daily gone after end date")
        checkEqual(try core.tasks(for: today).count, 0, "daily today still excluded after ending")

        let dailyFromToday = try core.createTask(title: "مطالعه", type: .daily, date: today)
        checkEqual(try core.tasks(for: today).count, 1, "daily created for today shows today")
        checkEqual(try core.tasks(for: yesterday).count, 0, "daily created for today does not show yesterday")
        try core.deleteTask(taskId: dailyFromToday.id, date: today, scope: .today)
        checkEqual(try core.tasks(for: today).count, 0, "delete today hides daily from today")
        checkEqual(try core.tasks(for: tomorrow).count, 1, "delete today keeps daily for tomorrow")

        let dailyFuture = try core.createTask(title: "پیاده‌روی", type: .daily, date: twoDaysLater)
        checkEqual(try core.tasks(for: today).count, 0, "future daily not visible today")
        checkEqual(try core.tasks(for: tomorrow).count, 1, "future daily not visible before start")
        checkEqual(
            try core.tasks(for: twoDaysLater).filter { $0.id == dailyFuture.id }.count,
            1,
            "future daily visible on its start date"
        )
        expectThrows(TaskNotOnDateError(), "future daily before start is not toggleable") {
            _ = try core.toggleCompletion(taskId: dailyFuture.id, date: tomorrow)
        }

        try core.deleteTask(taskId: dailyFuture.id, date: twoDaysLater, scope: .all)
        checkEqual(
            try core.tasks(for: twoDaysLater).filter { $0.id == dailyFuture.id }.count,
            0,
            "delete all at start removes daily entirely"
        )
        checkEqual(
            try core.tasks(for: Dates.addDays(twoDaysLater, 3)).filter { $0.id == dailyFuture.id }.count,
            0,
            "removed daily does not reappear later"
        )
        expectThrows(TaskNotFoundError(), "removed daily is missing after delete all at start") {
            _ = try core.toggleCompletion(taskId: dailyFuture.id, date: twoDaysLater)
        }
    }

    // MARK: - Title and version

    static func testTitleAndVersion(_ core: TaskCore) throws {
        let today = Dates.today
        let tomorrow = Dates.addDays(today, 1)

        let daily = try core.createTask(title: "عنوان اول", type: .daily, date: today)
        try core.updateTitle(taskId: daily.id, title: "  عنوان دوم  ")
        checkEqual(try core.tasks(for: today).first?.title, "عنوان دوم", "updateTitle trims and renames today")
        checkEqual(try core.tasks(for: tomorrow).first?.title, "عنوان دوم", "daily title change applies to all days")

        let set1 = try core.setCompletion(taskId: daily.id, date: today, done: true, expectedVersion: 0)
        checkEqual(
            set1,
            SetCompletionResult(done: true, version: 1, changed: true),
            "setCompletion with expectedVersion 0 succeeds"
        )
        expectThrows(VersionConflictError(), "setCompletion with stale version conflicts") {
            _ = try core.setCompletion(taskId: daily.id, date: today, done: false, expectedVersion: 0)
        }
        let set2 = try core.setCompletion(taskId: daily.id, date: today, done: false, expectedVersion: nil)
        checkEqual(
            set2,
            SetCompletionResult(done: false, version: 2, changed: true),
            "setCompletion without expectedVersion succeeds"
        )
        let set3 = try core.setCompletion(taskId: daily.id, date: today, done: false, expectedVersion: 2)
        checkEqual(
            set3,
            SetCompletionResult(done: false, version: 2, changed: false),
            "setCompletion no-op keeps version"
        )
        checkEqual(try core.tasks(for: today).first?.done, false, "setCompletion no-op keeps state")
    }

    // MARK: - Stats

    static func testStats(_ core: TaskCore) throws {
        let today = Dates.today
        let yesterday = Dates.addDays(today, -1)
        let tomorrow = Dates.addDays(today, 1)

        checkEqual(core.stats(from: "bad", to: today), [], "stats with invalid from returns empty")
        checkEqual(core.stats(from: today, to: "bad"), [], "stats with invalid to returns empty")
        checkEqual(core.stats(from: today, to: yesterday), [], "stats with reversed range returns empty")
        checkEqual(
            core.stats(from: Dates.addDays(today, -800), to: today),
            [],
            "stats over 800 days returns empty"
        )
        checkEqual(core.stats(from: today, to: today), [], "stats day without tasks returns empty")

        let onceToday = try core.createTask(title: "تسک امروز", type: .once, date: today)
        let dailyToday = try core.createTask(title: "تسک روزانه", type: .daily, date: today)
        let onceYesterday = try core.createTask(title: "تسک دیروز", type: .once, date: yesterday)
        _ = try core.createTask(title: "تسک فردا", type: .once, date: tomorrow)

        checkEqual(
            core.stats(from: yesterday, to: today),
            [
                DayStats(date: yesterday, total: 1, done: 0),
                DayStats(date: today, total: 2, done: 0)
            ],
            "stats counts applicable tasks and zero completions"
        )

        _ = try core.toggleCompletion(taskId: onceToday.id, date: today)
        _ = try core.toggleCompletion(taskId: onceYesterday.id, date: yesterday)

        var summary = core.activitySummary(today: today)
        checkEqual(summary.streak, 1, "activitySummary streak is 1 when today is incomplete")
        checkEqual(summary.perfect, 1, "activitySummary perfect is 1")
        checkEqual(summary.activeDays, 2, "activitySummary activeDays is 2")

        checkEqual(
            core.stats(from: today, to: today),
            [DayStats(date: today, total: 2, done: 1)],
            "stats today is 1 of 2 after one toggle"
        )

        _ = try core.toggleCompletion(taskId: dailyToday.id, date: today)
        summary = core.activitySummary(today: today)
        checkEqual(summary.streak, 2, "activitySummary streak is 2 when today becomes perfect")
        checkEqual(summary.perfect, 2, "activitySummary perfect is 2 when today becomes perfect")
        checkEqual(summary.activeDays, 2, "activitySummary activeDays stays 2")

        try core.deleteTask(taskId: dailyToday.id, date: today, scope: .today)
        checkEqual(
            core.stats(from: today, to: today),
            [DayStats(date: today, total: 1, done: 1)],
            "stats ignores excluded daily task"
        )
        checkEqual(
            core.stats(from: Dates.addDays(today, -799), to: today).count,
            2,
            "stats accepts an 800-day range and returns active days"
        )
    }

    // MARK: - Search

    static func testSearch(_ core: TaskCore) throws {
        let today = Dates.today
        let yesterday = Dates.addDays(today, -1)
        let tomorrow = Dates.addDays(today, 1)

        checkEqual(try core.searchTasks(query: "   "), [], "search with blank query returns empty")
        checkEqual(try core.searchTasks(query: "خرید"), [], "search with no tasks returns empty")

        let onceYesterday = try core.createTask(title: "خرید نان", type: .once, date: yesterday)
        let arabicYesterday = try core.createTask(title: "كتاب يادگاري", type: .once, date: yesterday)
        let onceToday = try core.createTask(title: "خرید ماست", type: .once, date: today)
        let dailyToday = try core.createTask(title: "ورزش  صبح", type: .daily, date: today)
        let futureDaily = try core.createTask(title: "یادگیری زبان", type: .daily, date: tomorrow)

        var groups = try core.searchTasks(query: "خرید")
        checkEqual(groups.map(\.date), [today, yesterday], "search groups results by date newest first")
        checkEqual(groups.count, 2, "search finds both purchase tasks")
        checkEqual(groups.first?.results.first?.taskId, onceToday.id, "today group holds today's task")
        checkEqual(groups.first?.results.first?.done, false, "today result starts not done")
        checkEqual(groups.last?.results.first?.taskId, onceYesterday.id, "yesterday group holds yesterday's task")
        checkEqual(groups.last?.results.first?.type, .once, "once result reports once type")

        groups = try core.searchTasks(query: "  خريد   ")
        checkEqual(groups.map(\.date), [today, yesterday], "search ignores extra spaces and Arabic yeh")
        checkEqual(groups.last?.results.first?.taskId, onceYesterday.id, "Arabic yeh query finds Persian title")

        groups = try core.searchTasks(query: "کتاب یادگاری")
        checkEqual(groups.count, 1, "search matches Arabic kaf and yeh title with Persian query")
        checkEqual(groups.first?.results.first?.taskId, arabicYesterday.id, "search Arabic-letter task id matches")
        checkEqual(groups.first?.date, yesterday, "search Arabic-letter task date matches")

        groups = try core.searchTasks(query: "ورزش صبح")
        checkEqual(groups.count, 1, "search collapses spaces in daily title")
        checkEqual(groups.first?.date, today, "daily search result date is today")
        checkEqual(groups.first?.results.first?.type, .daily, "daily search result type is daily")

        groups = try core.searchTasks(query: "یادگیری")
        checkEqual(groups.count, 1, "future daily search returns one result")
        checkEqual(groups.first?.date, tomorrow, "future daily result uses its start date")
        checkEqual(groups.first?.results.first?.done, false, "future daily result is not done")

        _ = try core.toggleCompletion(taskId: onceYesterday.id, date: yesterday)
        groups = try core.searchTasks(query: "خرید")
        checkEqual(groups.last?.results.first?.done, true, "search reflects completion state")

        _ = try core.toggleCompletion(taskId: dailyToday.id, date: today)
        groups = try core.searchTasks(query: "ورزش")
        checkEqual(groups.first?.date, today, "daily occurrence appears under today")
        checkEqual(groups.first?.results.first?.done, true, "daily occurrence shows done state")

        let firstStudy = try core.createTask(title: "مطالعه ریاضی", type: .once, date: today)
        let secondStudy = try core.createTask(title: "مطالعه تاریخ", type: .once, date: today)
        groups = try core.searchTasks(query: "مطالعه")
        checkEqual(groups.count, 1, "search groups same-day results under one date")
        checkEqual(
            groups.first?.results.map(\.taskId),
            [firstStudy.id, secondStudy.id],
            "search results keep task id order"
        )

        try core.deleteTask(taskId: dailyToday.id, date: today, scope: .today)
        groups = try core.searchTasks(query: "ورزش")
        checkEqual(groups, [], "search omits excluded daily occurrence")

        try core.deleteTask(taskId: futureDaily.id, date: tomorrow, scope: .today)
        groups = try core.searchTasks(query: "یادگیری")
        checkEqual(groups.count, 1, "future daily excluded on start moves to next occurrence")
        checkEqual(groups.first?.date, Dates.addDays(tomorrow, 1), "future daily next occurrence date")
    }

    // MARK: - Backup

    static func testBackup(_ core: TaskCore) throws {
        let today = Dates.today
        let yesterday = Dates.addDays(today, -1)
        let tomorrow = Dates.addDays(today, 1)

        let emptyData = try core.exportBackup()
        let emptyBackup = try core.decodeBackup(from: emptyData)
        checkEqual(emptyBackup.version, 1, "backup exports version 1")
        checkEqual(emptyBackup.tasks, [], "backup of empty database has no tasks")

        let once = try core.createTask(title: "خرید نان", type: .once, date: yesterday)
        let daily = try core.createTask(title: "ورزش", type: .daily, date: today)
        _ = try core.toggleCompletion(taskId: once.id, date: yesterday)
        _ = try core.toggleCompletion(taskId: daily.id, date: today)
        try core.deleteTask(taskId: daily.id, date: today, scope: .today)

        let data = try core.exportBackup()
        let backup = try core.decodeBackup(from: data)
        checkEqual(backup.version, 1, "exported backup decodes with version 1")
        checkEqual(backup.tasks.count, 2, "exported backup contains both tasks")
        checkEqual(backup.tasks[0].title, "خرید نان", "exported once task title")
        checkEqual(backup.tasks[0].type, "once", "exported once task type")
        checkEqual(backup.tasks[0].startDate, yesterday, "exported once task date")
        checkEqual(backup.tasks[0].completions, [yesterday], "exported once task completions")
        checkEqual(backup.tasks[0].exclusions, [], "exported once task has no exclusions")
        checkEqual(backup.tasks[1].title, "ورزش", "exported daily task title")
        checkEqual(backup.tasks[1].type, "daily", "exported daily task type")
        checkEqual(backup.tasks[1].startDate, today, "exported daily task start date")
        checkEqual(backup.tasks[1].completions, [], "exported daily task completions cleared by exclusion")
        checkEqual(backup.tasks[1].exclusions, [today], "exported daily task exclusions")

        expectThrows(BackupError("فایل پشتیبان معتبر نیست"), "decode rejects invalid JSON") {
            _ = try core.decodeBackup(from: Data("not json".utf8))
        }
        expectThrows(BackupError("نسخهٔ فایل پشتیبان پشتیبانی نمی‌شود"), "decode rejects unsupported version") {
            _ = try core.decodeBackup(from: Data("{\"version\":2,\"tasks\":[]}".utf8))
        }
        expectThrows(InvalidInputError("عنوان تسک نامعتبر است"), "import rejects blank title") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "   ", type: "once", startDate: today, endDate: nil, completions: [], exclusions: [])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        expectThrows(InvalidInputError("نوع تسک نامعتبر است"), "import rejects invalid type") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "تسک", type: "monthly", startDate: today, endDate: nil, completions: [], exclusions: [])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        expectThrows(InvalidInputError("روزهای هفته نامعتبر است"), "import rejects weekly without weekdays") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "تسک", type: "weekly", startDate: today, endDate: nil, completions: [], exclusions: [])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        expectThrows(InvalidInputError("روزهای هفته نامعتبر است"), "import rejects invalid weekday") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "تسک", type: "weekly", startDate: today, endDate: nil, completions: [], exclusions: [], weekdays: [9])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "import rejects invalid start date") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "تسک", type: "once", startDate: "2024-02-30", endDate: nil, completions: [], exclusions: [])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "import rejects invalid completion date") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "تسک", type: "once", startDate: today, endDate: nil, completions: ["bad"], exclusions: [])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "import rejects invalid exclusion date") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "تسک", type: "daily", startDate: today, endDate: nil, completions: [], exclusions: ["bad"])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        expectThrows(InvalidInputError("تاریخ نامعتبر است"), "import rejects daily end before start") {
            let bad = TaskBackup(version: 1, tasks: [
                TaskBackupTask(title: "تسک", type: "daily", startDate: today, endDate: today, completions: [], exclusions: [])
            ])
            _ = try core.importBackup(bad, mode: .merge)
        }
        checkEqual(try core.tasks(for: yesterday).count, 1, "failed validation leaves tasks unchanged")

        let spaced = TaskBackup(version: 1, tasks: [
            TaskBackupTask(title: "  تسک تازه  ", type: "once", startDate: tomorrow, endDate: nil, completions: [], exclusions: [])
        ])
        let spacedResult = try core.importBackup(spaced, mode: .merge)
        checkEqual(spacedResult.addedTasks, 1, "import adds task with padded title")
        let tomorrowTitles = try core.tasks(for: tomorrow).map(\.title)
        check(tomorrowTitles.contains("تسک تازه"), "import trims task title")

        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let other = try TaskCore(path: directory.appendingPathComponent("taskmap.sqlite").path)
        let existingOnce = try other.createTask(title: "خرید نان", type: .once, date: yesterday)
        _ = try other.toggleCompletion(taskId: existingOnce.id, date: yesterday)

        let merged = try other.importBackup(from: data, mode: .merge)
        checkEqual(
            merged,
            BackupImportResult(addedTasks: 1, mergedTasks: 1, addedCompletions: 0, addedExclusions: 1),
            "merge adds new task and joins matching one"
        )
        checkEqual(try other.tasks(for: yesterday).count, 1, "merge does not duplicate matching task")
        checkEqual(try other.tasks(for: yesterday).first?.done, true, "merge keeps matching task completion")
        checkEqual(try other.tasks(for: today).count, 0, "merged daily task excluded today")
        checkEqual(try other.tasks(for: tomorrow).count, 1, "merged daily task repeats tomorrow")

        let mergedAgain = try other.importBackup(from: data, mode: .merge)
        checkEqual(
            mergedAgain,
            BackupImportResult(addedTasks: 0, mergedTasks: 2, addedCompletions: 0, addedExclusions: 0),
            "repeated merge is idempotent"
        )

        _ = try other.createTask(title: "تسک قدیمی", type: .once, date: today)
        let replaced = try other.importBackup(from: data, mode: .replace)
        checkEqual(
            replaced,
            BackupImportResult(addedTasks: 2, mergedTasks: 0, addedCompletions: 1, addedExclusions: 1),
            "replace swaps all data with backup"
        )
        checkEqual(try other.searchTasks(query: "قدیمی"), [], "replace removes tasks missing from backup")
        let replacedOnce = try other.tasks(for: yesterday)
        checkEqual(replacedOnce.count, 1, "replace restores once task")
        checkEqual(replacedOnce.first?.title, "خرید نان", "replace restores once title")
        checkEqual(replacedOnce.first?.done, true, "replace restores once completion")
        checkEqual(try other.tasks(for: today).count, 0, "replace restores daily exclusion")
        checkEqual(try other.tasks(for: tomorrow).count, 1, "replace restores daily task")
    }

    // MARK: - Weekly

    static func testWeeklyFlow(_ core: TaskCore) throws {
        let today = Dates.today
        let yesterday = Dates.addDays(today, -1)
        let tomorrow = Dates.addDays(today, 1)
        let todayIndex = Dates.weekdayIndex(today)
        let tomorrowIndex = Dates.weekdayIndex(tomorrow)

        let weekly = try core.createTask(
            title: "باشگاه",
            type: .weekly,
            date: today,
            weekdays: [todayIndex, tomorrowIndex]
        )
        checkEqual(weekly.type, .weekly, "weekly task reports weekly type")
        let todayIDs = try core.tasks(for: today).map(\.id)
        check(todayIDs.contains(weekly.id), "weekly task applies on a selected weekday")
        let tomorrowIDs = try core.tasks(for: tomorrow).map(\.id)
        check(tomorrowIDs.contains(weekly.id), "weekly task applies on its other selected weekday")

        let dayAfter = Dates.addDays(today, 2)
        if Dates.weekdayIndex(dayAfter) != todayIndex, Dates.weekdayIndex(dayAfter) != tomorrowIndex {
            let dayAfterIDs = try core.tasks(for: dayAfter).map(\.id)
            check(!dayAfterIDs.contains(weekly.id), "weekly task skips unselected weekdays")
        }
        checkEqual(try core.tasks(for: yesterday).count, 0, "weekly task does not appear before its start")

        let toggled = try core.toggleCompletion(taskId: weekly.id, date: today)
        checkEqual(toggled.done, true, "weekly task can be toggled on a selected day")
        checkEqual(
            core.stats(from: today, to: today),
            [DayStats(date: today, total: 1, done: 1)],
            "weekly task counts in stats on a selected day"
        )
        let skippedDay = Dates.addDays(today, 2)
        if Dates.weekdayIndex(skippedDay) != todayIndex, Dates.weekdayIndex(skippedDay) != tomorrowIndex {
            checkEqual(core.stats(from: skippedDay, to: skippedDay), [], "weekly task does not count on unselected day")
            expectThrows(TaskNotOnDateError(), "toggle weekly task on unselected weekday") {
                _ = try core.toggleCompletion(taskId: weekly.id, date: skippedDay)
            }
        }

        let searchGroups = try core.searchTasks(query: "باشگاه")
        checkEqual(searchGroups.map(\.date), [today], "search finds weekly task on its selected day")
        checkEqual(searchGroups.first?.results.first?.done, true, "search shows weekly completion")

        try core.deleteTask(taskId: weekly.id, date: today, scope: .today)
        let excludedTodayIDs = try core.tasks(for: today).map(\.id)
        check(!excludedTodayIDs.contains(weekly.id), "weekly delete today removes only that day")
        let stillTomorrowIDs = try core.tasks(for: tomorrow).map(\.id)
        check(stillTomorrowIDs.contains(weekly.id), "weekly delete today keeps other weekdays")

        try core.deleteTask(taskId: weekly.id, date: tomorrow, scope: .all)
        let endedTomorrowIDs = try core.tasks(for: tomorrow).map(\.id)
        check(!endedTomorrowIDs.contains(weekly.id), "weekly delete all from tomorrow ends task")
        let endedLaterIDs = try core.tasks(for: Dates.addDays(tomorrow, 7)).map(\.id)
        check(!endedLaterIDs.contains(weekly.id), "ended weekly task never returns")

        let pastWeekly = try core.createTask(
            title: "شنا",
            type: .weekly,
            date: yesterday,
            weekdays: [todayIndex]
        )
        checkEqual(try core.tasks(for: yesterday).count, 0, "weekly task created for past starts today")
        let pastIDs = try core.tasks(for: today).map(\.id)
        check(pastIDs.contains(pastWeekly.id), "past weekly task starts on today when weekday matches")

        let futureWeekly = try core.createTask(
            title: "دوچرخه",
            type: .weekly,
            date: tomorrow,
            weekdays: [tomorrowIndex]
        )
        let futureTomorrowIDs = try core.tasks(for: tomorrow).map(\.id)
        check(futureTomorrowIDs.contains(futureWeekly.id), "future weekly task appears on its start weekday")
        let todayBeforeStartIDs = try core.tasks(for: today).map(\.id)
        check(!todayBeforeStartIDs.contains(futureWeekly.id), "future weekly task does not appear before start")

        let backup = try core.makeBackup()
        let backedWeekly = backup.tasks.first { $0.title == "دوچرخه" }
        checkEqual(backedWeekly?.type, "weekly", "backup keeps weekly type")
        checkEqual(backedWeekly?.weekdays, Optional([tomorrowIndex]), "backup keeps weekly weekdays")

        let legacyJSON = """
        {"version":1,"tasks":[{"title":"قدیمی","type":"once","startDate":"\(today)","completions":[],"exclusions":[]}]}
        """
        let legacy = try core.decodeBackup(from: Data(legacyJSON.utf8))
        checkEqual(legacy.tasks.first?.weekdays, nil, "old backup without weekdays still decodes")

        let importedJSON = """
        {"version":1,"tasks":[{"title":"هفتگی تازه","type":"weekly","startDate":"\(today)","completions":[],"exclusions":[],"weekdays":[\(todayIndex)]}]}
        """
        let imported = try core.importBackup(from: Data(importedJSON.utf8), mode: .merge)
        checkEqual(imported.addedTasks, 1, "import accepts weekly task with weekdays")
        let importedTitles = try core.tasks(for: today).map(\.title)
        check(importedTitles.contains("هفتگی تازه"), "imported weekly task appears on its weekday")
    }

    // MARK: - Persistence

    static func testPersistence() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("taskmap.sqlite").path
        let today = Dates.today

        var taskId: Int64 = 0
        do {
            let core = try TaskCore(path: path)
            let task = try core.createTask(title: "ماندگار", type: .once, date: today)
            taskId = task.id
            _ = try core.toggleCompletion(taskId: task.id, date: today)
        }

        let reopened = try TaskCore(path: path)
        checkEqual(try reopened.db.userVersion(), 2, "user_version stays 2 after reopening")
        let items = try reopened.tasks(for: today)
        checkEqual(items.count, 1, "data persists after reopening database")
        checkEqual(items.first?.id, taskId, "id persists after reopening database")
        checkEqual(items.first?.title, "ماندگار", "title persists after reopening database")
        checkEqual(items.first?.done, true, "completion persists after reopening database")
    }
}
