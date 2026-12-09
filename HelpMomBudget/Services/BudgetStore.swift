import Foundation
import Observation
import SwiftData

/// Owns the current month's running total and the month rollover logic.
@MainActor
@Observable
final class BudgetStore {
    private let context: ModelContext
    private let api: BudgetAPIService
    private let calendar: Calendar
    private var isSyncing = false
    private var isSyncingCurrent = false

    private(set) var current: CurrentMonthTotal

    init(context: ModelContext,
         api: BudgetAPIService,
         calendar: Calendar = .current,
         now: Date = .now) {
        self.context = context
        self.api = api
        self.calendar = calendar

        if let existing = try? context.fetch(FetchDescriptor<CurrentMonthTotal>()).first {
            current = existing
        } else {
            let fresh = CurrentMonthTotal(monthKey: MonthKey(date: now, calendar: calendar))
            context.insert(fresh)
            try? context.save()
            current = fresh
        }
    }

    var totalText: String { Money.format(cents: current.totalCents) }
    var monthName: String { current.monthKey.displayName }
    var canUndo: Bool { current.lastAddedCents != nil }

    // MARK: - Adding money

    func add(cents: Int, now: Date = .now) {
        guard cents > 0 else { return }
        // If the app was left open across midnight on the 1st, roll over first
        // so the new amount lands in the right month.
        refresh(now: now)
        current.totalCents += cents
        current.lastAddedCents = cents
        current.needsSync = true
        try? context.save()
        Task { await syncCurrentMonth() }
    }

    func undoLastAdd() {
        guard let last = current.lastAddedCents else { return }
        current.totalCents = max(0, current.totalCents - last)
        current.lastAddedCents = nil
        current.needsSync = true
        try? context.save()
        Task { await syncCurrentMonth() }
    }

    // MARK: - Month rollover

    /// Call on launch, when the app becomes active, and when the day changes.
    /// If a new month has started, archives the old total, resets to $0,
    /// and uploads anything the backend hasn't confirmed yet.
    func refresh(now: Date = .now) {
        rollOverIfNeeded(now: now)
        Task {
            await syncPendingRecords()
            await syncCurrentMonth()
        }
    }

    func rollOverIfNeeded(now: Date = .now) {
        let thisMonth = MonthKey(date: now, calendar: calendar)
        var month = current.monthKey
        guard month < thisMonth else { return } // same month (or clock moved back)

        // Archive the month that was in progress...
        saveRecord(for: month, totalCents: current.totalCents)
        // ...and record $0 for any whole months the app wasn't opened at all.
        month = month.next
        while month < thisMonth {
            saveRecord(for: month, totalCents: 0)
            month = month.next
        }

        current.year = thisMonth.year
        current.month = thisMonth.month
        current.totalCents = 0
        current.lastAddedCents = nil
        current.needsSync = true // so the new month shows up in the backend at $0
        try? context.save()
    }

    private func saveRecord(for month: MonthKey, totalCents: Int) {
        let id = month.id
        let existing = try? context.fetch(
            FetchDescriptor<MonthlyRecord>(predicate: #Predicate { $0.monthId == id })
        ).first

        if let existing {
            existing.totalCents = totalCents
            existing.isSynced = false
        } else {
            context.insert(MonthlyRecord(monthKey: month, totalCents: totalCents))
        }
    }

    // MARK: - Backend sync

    /// Sends the running total of the month in progress, so the backend is
    /// always up to date. If it fails (e.g. offline), `needsSync` stays true
    /// and the next add, undo or refresh tries again.
    func syncCurrentMonth() async {
        guard !isSyncingCurrent else { return }
        isSyncingCurrent = true
        defer { isSyncingCurrent = false }

        // Loop in case the total changes again while a request is in flight.
        while current.needsSync {
            let payload = current.payload
            do {
                try await api.saveMonthlyTotal(payload)
                if current.payload == payload {
                    current.needsSync = false
                    try? context.save()
                }
            } catch {
                print("[BudgetStore] sync failed for current month \(payload.month): \(error)")
                return
            }
        }
    }

    /// Sends every archived month not yet confirmed by the API.
    /// Failures are left flagged and retried on the next refresh.
    func syncPendingRecords() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        let pending = (try? context.fetch(
            FetchDescriptor<MonthlyRecord>(
                predicate: #Predicate { !$0.isSynced },
                sortBy: [SortDescriptor(\.monthId)]
            )
        )) ?? []

        for record in pending {
            do {
                try await api.saveMonthlyTotal(record.payload)
                record.isSynced = true
                record.syncedAt = .now
                try? context.save()
            } catch {
                print("[BudgetStore] sync failed for \(record.monthId): \(error)")
                return // likely offline; try again later
            }
        }
    }
}
