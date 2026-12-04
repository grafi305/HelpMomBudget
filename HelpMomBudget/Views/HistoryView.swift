import SwiftData
import SwiftUI

struct HistoryView: View {
    @Query(sort: \MonthlyRecord.monthId, order: .reverse) private var records: [MonthlyRecord]

    var body: some View {
        List {
            if records.isEmpty {
                ContentUnavailableView(
                    "No past months yet",
                    systemImage: "calendar",
                    description: Text("Each month's total is saved here on the 1st of the next month.")
                )
            } else {
                ForEach(records) { record in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.monthKey.displayName)
                                .font(.body)
                            Text(record.isSynced ? "Saved to cloud" : "Waiting to upload")
                                .font(.caption)
                                .foregroundStyle(record.isSynced ? Color.secondary : Color.orange)
                        }
                        Spacer()
                        Text(Money.format(cents: record.totalCents))
                            .font(.body.monospacedDigit().bold())
                    }
                }
            }
        }
        .navigationTitle("History")
    }
}

#Preview {
    let container = try! ModelContainer(for: CurrentMonthTotal.self, MonthlyRecord.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let oct = MonthlyRecord(monthKey: MonthKey(year: 2026, month: 10), totalCents: 61_220)
    oct.isSynced = true
    container.mainContext.insert(oct)
    container.mainContext.insert(MonthlyRecord(monthKey: MonthKey(year: 2026, month: 11), totalCents: 48_500))
    return NavigationStack { HistoryView() }
        .modelContainer(container)
}
