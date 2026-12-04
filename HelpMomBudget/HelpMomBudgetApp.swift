import SwiftData
import SwiftUI

@main
struct HelpMomBudgetApp: App {
    private let container: ModelContainer
    @State private var store: BudgetStore

    init() {
        let container: ModelContainer
        do {
            container = try ModelContainer(for: CurrentMonthTotal.self, MonthlyRecord.self)
        } catch {
            fatalError("Could not open the local database: \(error)")
        }
        self.container = container
        // Swap PlaceholderBudgetAPI for HTTPBudgetAPI(baseURL:) once a backend exists.
        _store = State(initialValue: BudgetStore(context: container.mainContext,
                                                 api: PlaceholderBudgetAPI()))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
        .modelContainer(container)
    }
}
