import Foundation

enum Dates {
    static let WEEKS = 53
    static let persianMonths = [
        "فروردین", "اردیبهشت", "خرداد", "تیر", "مرداد", "شهریور",
        "مهر", "آبان", "آذر", "دی", "بهمن", "اسفند"
    ]
    static let weekdayNames = [
        "شنبه", "یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه"
    ]

    static var today: String {
        dateKey(Date())
    }

    static func dateKey(_ date: Date) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }

    static func isValidDate(_ key: String) -> Bool {
        guard key.range(of: "^[0-9]{4}-[0-9]{2}-[0-9]{2}$", options: .regularExpression) != nil else {
            return false
        }
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return false
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: components) else { return false }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day
    }

    private static func date(from key: String) -> Date? {
        guard isValidDate(key) else { return nil }
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return Calendar(identifier: .gregorian).date(from: components)
    }

    static func addDays(_ key: String, _ count: Int) -> String {
        guard let base = date(from: key) else { return key }
        let calendar = Calendar(identifier: .gregorian)
        guard let moved = calendar.date(byAdding: .day, value: count, to: base) else { return key }
        return dateKey(moved)
    }

    static func countDaysInclusive(from: String, to: String) -> Int {
        guard from <= to, let start = date(from: from), let end = date(from: to) else { return 0 }
        let calendar = Calendar(identifier: .gregorian)
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        return days + 1
    }

    static func weekdayIndex(_ key: String) -> Int {
        guard let base = date(from: key) else { return 0 }
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: base)
        return weekday % 7
    }

    static func rangeFor(today: String) -> (start: String, end: String) {
        let start = addDays(today, -weekdayIndex(today) - (WEEKS - 1) * 7)
        let end = addDays(start, WEEKS * 7 - 1)
        return (start, end)
    }

    static func dailyStartDate(selected: String, today: String) -> String {
        selected < today ? today : selected
    }

    static func persianYearMonth(_ key: String) -> (year: Int, month: Int)? {
        guard let parts = persianComponents(for: key) else { return nil }
        return (parts.year, parts.month)
    }

    static func shiftPersianMonth(year: Int, month: Int, by delta: Int) -> (year: Int, month: Int) {
        let index = year * 12 + (month - 1) + delta
        let newYear = index / 12
        let newMonth = index % 12 + 1
        return (newYear, newMonth)
    }

    static func persianMonthDays(year: Int, month: Int) -> (first: String, count: Int)? {
        var calendar = Calendar(identifier: .persian)
        calendar.locale = Locale(identifier: "fa_IR")
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        components.hour = 12
        guard let firstDate = calendar.date(from: components) else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: firstDate)
        guard parts.year == year, parts.month == month, parts.day == 1 else { return nil }
        guard let range = calendar.range(of: .day, in: .month, for: firstDate) else { return nil }
        return (dateKey(firstDate), range.count)
    }

    private static func persianComponents(for key: String) -> (year: Int, month: Int, day: Int)? {
        guard let base = date(from: key) else { return nil }
        var calendar = Calendar(identifier: .persian)
        calendar.locale = Locale(identifier: "fa_IR")
        let parts = calendar.dateComponents([.year, .month, .day], from: base)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return (year, month, day)
    }

    static func formatFull(_ key: String) -> String {
        guard let parts = persianComponents(for: key) else { return key }
        let weekday = weekdayNames[weekdayIndex(key)]
        let month = persianMonths[parts.month - 1]
        return "\(weekday) \(fa(parts.day)) \(month) \(fa(parts.year))"
    }

    static func formatMonth(_ key: String) -> String {
        guard let parts = persianComponents(for: key) else { return "" }
        return persianMonths[parts.month - 1]
    }

    static func persianMonthId(_ key: String) -> String {
        guard let parts = persianComponents(for: key) else { return "" }
        return String(format: "%04d-%02d", parts.year, parts.month)
    }

    static func persianYearId(_ key: String) -> String {
        guard let parts = persianComponents(for: key) else { return "" }
        return String(parts.year)
    }

    static func fa(_ number: Int, grouping: Bool = false) -> String {
        let negative = number < 0
        let raw = String(number.magnitude)
        var digits = ""
        if grouping {
            digits.reserveCapacity(raw.count + raw.count / 3)
            for (index, character) in raw.enumerated() {
                if index > 0, (raw.count - index) % 3 == 0 {
                    digits.append("٬")
                }
                digits.append(character)
            }
        } else {
            digits = raw
        }
        let converted = String(digits.map { persianDigit($0) })
        return negative ? "-\(converted)" : converted
    }

    private static func persianDigit(_ character: Character) -> Character {
        guard let ascii = character.asciiValue, ascii >= 48, ascii <= 57,
              let scalar = UnicodeScalar(0x06F0 + Int(ascii - 48)) else {
            return character
        }
        return Character(scalar)
    }
}
