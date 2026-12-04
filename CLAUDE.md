This project is for an iOS app called "HelpMomBudget" where it will allow people to put in a number and it will keep track of that in a database. That number resets every month but the previous months are recorded. It will utilize AWS S3 buckets or some other database like DynamoDB maybe. Whatever comes out cheaper to start. It will have a CI/CD pipeline to auto update from github.

## How the app works

HelpMomBudget tracks **total grocery spending per month**. No items or categories: only dollar amounts and monthly totals.

- The user types an amount (e.g. `285`) and taps **Add**. It's added to the current month's running total (`$285` + `$200` = `$485`). The last add can be undone once.
- On launch, when the app returns to the foreground, and when the date changes (`NSCalendarDayChanged`), `BudgetStore.refresh()` checks for a new month. If one started, the old month's total is saved as a `MonthlyRecord`, any skipped months get a `$0` record, and the running total resets to `$0`.
- Archived months are uploaded through `BudgetAPIService`. Records stay `isSynced = false` until the API succeeds and are retried on the next refresh, so being offline loses nothing.
- The History screen lists past months from local storage, newest first.

## Code map

- `HelpMomBudget/HelpMomBudgetApp.swift`: entry point. Creates the SwiftData container and picks the API implementation.
- `Models/BudgetModels.swift`: SwiftData models `CurrentMonthTotal` (one row) and `MonthlyRecord`, the `MonthlyTotalPayload` wire format, and `Money` (formatting and parsing). Money is stored as **Int cents**.
- `Models/MonthKey.swift`: year+month value type (`"2026-11"`).
- `Services/BudgetStore.swift`: add/undo, month rollover, and sync of pending records.
- `Services/BudgetAPIService.swift`: the `BudgetAPIService` protocol, `PlaceholderBudgetAPI` (in use now; it only logs) and `HTTPBudgetAPI` (`PUT {baseURL}/months/{yyyy-MM}`, JSON body, optional `x-api-key`).
- `Views/`: `ContentView` (big total plus add field) and `HistoryView`.

## Notes

- SwiftUI, SwiftData, iOS 17+, Swift 5 language mode. Needs Xcode 16+ (the project uses folder-synced groups, so new files in `HelpMomBudget/` are picked up without editing `project.pbxproj`).
- Set a Development Team under Signing & Capabilities before running on a real device. Bundle id: `com.helpmombudget.app`.
- To connect a backend, replace `PlaceholderBudgetAPI()` in `HelpMomBudgetApp.swift` with `HTTPBudgetAPI(baseURL:apiKey:)`. The endpoint should upsert by month.
