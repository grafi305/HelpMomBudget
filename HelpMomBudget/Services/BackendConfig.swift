import Foundation

/// Backend connection settings, read from `BackendConfig.plist` in the app bundle.
///
/// That file holds the API URL and API key, so it is git-ignored and never
/// pushed to GitHub. Copy `BackendConfig.example.plist` from the repo root into
/// the `HelpMomBudget/` folder as `BackendConfig.plist` and fill in the values
/// from `terraform output`. Without the file, the app uses `PlaceholderBudgetAPI`.
struct BackendConfig {
    let baseURL: URL
    let apiKey: String

    static func load(from bundle: Bundle = .main) -> BackendConfig? {
        guard let fileURL = bundle.url(forResource: "BackendConfig", withExtension: "plist"),
              let values = NSDictionary(contentsOf: fileURL) as? [String: Any],
              let urlString = values["APIBaseURL"] as? String,
              let baseURL = URL(string: urlString),
              let apiKey = values["APIKey"] as? String,
              !apiKey.isEmpty,
              !apiKey.hasPrefix("PASTE") else {
            return nil
        }
        return BackendConfig(baseURL: baseURL, apiKey: apiKey)
    }
}
