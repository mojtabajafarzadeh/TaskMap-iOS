import Foundation

struct DayStats: Equatable {
    let date: String
    let total: Int
    let done: Int
}

struct ActivitySummary: Equatable {
    let streak: Int
    let perfect: Int
    let activeDays: Int

    static let zero = ActivitySummary(streak: 0, perfect: 0, activeDays: 0)
}

func summarizeStats(_ stats: [DayStats], today: String) -> ActivitySummary {
    var byDate: [String: DayStats] = [:]
    byDate.reserveCapacity(stats.count)
    for day in stats where day.total > 0 {
        byDate[day.date] = day
    }

    var perfect = 0
    var activeDays = 0
    for day in byDate.values where day.date <= today {
        activeDays += 1
        if day.done == day.total {
            perfect += 1
        }
    }

    var streak = 0
    if Dates.isValidDate(today) {
        let todayStats = byDate[today]
        let todayPerfect = todayStats.map { $0.total > 0 && $0.done == $0.total } ?? false
        var cursor = todayPerfect ? today : Dates.addDays(today, -1)
        while let day = byDate[cursor], day.total > 0, day.done == day.total {
            streak += 1
            cursor = Dates.addDays(cursor, -1)
        }
    }

    return ActivitySummary(streak: streak, perfect: perfect, activeDays: activeDays)
}

private let dayStatsSQL = """
SELECT COUNT(*),
       COALESCE(SUM(CASE WHEN c.task_id IS NOT NULL THEN 1 ELSE 0 END), 0)
FROM tasks t
LEFT JOIN task_completions c ON c.task_id = t.id AND c.date = ?1
WHERE ((t.type = 'once' AND t.start_date = ?1)
    OR (t.type = 'daily' AND t.start_date <= ?1 AND (t.end_date IS NULL OR t.end_date > ?1))
    OR (t.type = 'weekly' AND t.start_date <= ?1 AND (t.end_date IS NULL OR t.end_date > ?1)
        AND instr(',' || COALESCE(t.weekdays, '') || ',', ',' || ?2 || ',') > 0))
  AND NOT EXISTS (SELECT 1 FROM task_exclusions x WHERE x.task_id = t.id AND x.date = ?1)
"""

extension TaskCore {
    func stats(from: String, to: String) -> [DayStats] {
        guard Dates.isValidDate(from), Dates.isValidDate(to), from <= to else { return [] }
        guard Dates.countDaysInclusive(from: from, to: to) <= 800 else { return [] }
        guard let statement = try? db.prepare(dayStatsSQL) else { return [] }
        var result: [DayStats] = []
        var cursor = from
        while cursor <= to {
            do {
                try statement.bind([
                    .text(cursor),
                    .text(String(Dates.weekdayIndex(cursor)))
                ])
                if try statement.step() {
                    let total = Int(statement.int(0))
                    let done = Int(statement.int(1))
                    if total > 0 {
                        result.append(DayStats(date: cursor, total: total, done: done))
                    }
                }
                statement.reset()
            } catch {
                return result
            }
            if cursor == to { break }
            cursor = Dates.addDays(cursor, 1)
        }
        return result
    }

    func activitySummary(today: String) -> ActivitySummary {
        let range = Dates.rangeFor(today: today)
        return summarizeStats(stats(from: range.start, to: range.end), today: today)
    }
}
