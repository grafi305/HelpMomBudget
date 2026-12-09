import Foundation
import SwiftData

/// The running total for the month currently in progress.
/// There is only ever one of these rows in the store.
/// Money is stored as whole cents to avoid floating-point rounding errors.
@Model
final class CurrentMonthTotal {
    var year: Int
    var month: Int
    var totalCents: Int
    /// The most recent amount added, so a typo can be undone once.
    var lastAddedCents: Int?
    /// True when the running total changed and the backend hasn't confirmed it yet.
    var needsSync: Bool = false

    init(monthKey: MonthKey, totalCents: Int = 0) {
        self.year = monthKey.year
        self.month = monthKey.month
        self.totalCents = totalCents
        self.lastAddedCents = nil
        self.needsSync = false
    }

    var monthKey: MonthKey { MonthKey(year: year, month: month) }

    /// What gets sent to the backend for the month in progress.
    var payload: MonthlyTotalPayload {
        MonthlyTotalPayload(month: monthKey.id, year: year, monthNumber: month, totalCents: totalCents)
    }
}

/// The final total of a finished month. Kept locally for the history screen,
/// and flagged until it has been sent to the backend API.
@Model
final class MonthlyRecord {
    @Attribute(.unique) var monthId: String // "2026-11"
    var year: Int
    var month: Int
    var totalCents: Int
    var isSynced: Bool
    var syncedAt: Date?

    init(monthKey: MonthKey, totalCents: Int) {
        self.monthId = monthKey.id
        self.year = monthKey.year
        self.month = monthKey.month
        self.totalCents = totalCents
        self.isSynced = false
        self.syncedAt = nil
    }

    var monthKey: MonthKey { MonthKey(year: year, month: month) }

    /// What gets sent to the backend.
    var payload: MonthlyTotalPayload {
        MonthlyTotalPayload(month: monthId, year: year, monthNumber: month, totalCents: totalCents)
    }
}

/// Wire format for a finished month's total, e.g.
/// `{"month":"2026-11","year":2026,"monthNumber":11,"totalCents":48500}`
struct MonthlyTotalPayload: Codable, Equatable {
    let month: String
    let year: Int
    let monthNumber: Int
    let totalCents: Int
}

enum Money {
    static let currencyCode = "USD"

    static func format(cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: currencyCode))
    }

    /// Parses user input like "285", "$285.50" or "1,200" into cents.
    /// Returns nil for empty, invalid, zero or negative amounts.
    static func parseCents(_ text: String) -> Int? {
        let cleaned = text
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: Locale.current.groupingSeparator ?? ",", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty,
              let value = Decimal(string: cleaned, locale: .current) else { return nil }
        let cents = Int((NSDecimalNumber(decimal: value).doubleValue * 100).rounded())
        guard cents > 0, cents < 100_000_000 else { return nil } // up to $999,999.99
        return cents
    }
}
