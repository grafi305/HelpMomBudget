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

        // Use the real AWS backend when BackendConfig.plist is present,
        // otherwise the placeholder that only logs.
        let api: BudgetAPIService
        if let config = BackendConfig.load() {
            api = HTTPBudgetAPI(baseURL: config.baseURL, apiKey: config.apiKey)
        } else {
            print("[HelpMomBudget] BackendConfig.plist not found: using PlaceholderBudgetAPI")
            api = PlaceholderBudgetAPI()
        }
        _store = State(initialValue: BudgetStore(context: container.mainContext, api: api))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
        .modelContainer(container)
    }
}
