import Foundation

/// A calendar month (year + month), used as the identity for monthly totals.
struct MonthKey: Hashable, Comparable, Codable {
    let year: Int
    let month: Int // 1...12

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month], from: date)
        self.year = parts.year ?? 1970
        self.month = parts.month ?? 1
    }

    /// Stable string id, e.g. "2026-11". Sorts correctly as a string.
    var id: String { String(format: "%04d-%02d", year, month) }

    /// The month after this one.
    var next: MonthKey {
        month == 12 ? MonthKey(year: year + 1, month: 1) : MonthKey(year: year, month: month + 1)
    }

    /// Human-readable name, e.g. "November 2026".
    var displayName: String {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = 1
        guard let date = Calendar.current.date(from: parts) else { return id }
        return date.formatted(.dateTime.month(.wide).year())
    }

    static func < (lhs: MonthKey, rhs: MonthKey) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }
}
