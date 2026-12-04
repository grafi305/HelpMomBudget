import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(BudgetStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    @State private var amountText = ""
    @State private var showInvalidAmount = false
    @FocusState private var amountFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                totalCard
                addAmountSection
                Spacer()
            }
            .padding()
            .navigationTitle("HelpMomBudget")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        HistoryView()
                    } label: {
                        Label("History", systemImage: "clock.arrow.circlepath")
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { amountFocused = false }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { amountFocused = false }
        }
        // Check for a new month on launch, when returning to the app,
        // and when the date changes while the app is open (e.g. at midnight).
        .onAppear { store.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            store.refresh()
        }
    }

    private var totalCard: some View {
        VStack(spacing: 8) {
            Text(store.monthName)
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(store.totalText)
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .contentTransition(.numericText())
                .animation(.snappy, value: store.current.totalCents)
            Text("spent on groceries this month")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 24))
    }

    private var addAmountSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                HStack {
                    Text("$").foregroundStyle(.secondary)
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .focused($amountFocused)
                        .onSubmit(addAmount)
                }
                .font(.title2)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                Button(action: addAmount) {
                    Text("Add")
                        .font(.title3.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(amountText.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if showInvalidAmount {
                Text("Please enter an amount greater than $0.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if let last = store.current.lastAddedCents {
                Button("Undo last add (\(Money.format(cents: last)))", role: .destructive) {
                    withAnimation { store.undoLastAdd() }
                }
                .font(.footnote)
            }
        }
    }

    private func addAmount() {
        guard let cents = Money.parseCents(amountText) else {
            showInvalidAmount = true
            return
        }
        showInvalidAmount = false
        withAnimation { store.add(cents: cents) }
        amountText = ""
        amountFocused = false
    }
}

#Preview {
    let container = try! ModelContainer(for: CurrentMonthTotal.self, MonthlyRecord.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let store = BudgetStore(context: container.mainContext, api: PlaceholderBudgetAPI())
    store.add(cents: 28_500)
    return ContentView()
        .environment(store)
        .modelContainer(container)
}
