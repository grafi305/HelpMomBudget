import Foundation

/// The backend contract. Swap the implementation in `HelpMomBudgetApp`
/// when a real backend (e.g. API Gateway + Lambda + DynamoDB) exists.
protocol BudgetAPIService: Sendable {
    /// Store one finished month's total. Must be idempotent: sending the
    /// same month twice should overwrite, not duplicate.
    func saveMonthlyTotal(_ payload: MonthlyTotalPayload) async throws
}

/// Placeholder used until a backend exists. Pretends the upload worked.
struct PlaceholderBudgetAPI: BudgetAPIService {
    func saveMonthlyTotal(_ payload: MonthlyTotalPayload) async throws {
        try await Task.sleep(for: .milliseconds(300))
        print("[PlaceholderBudgetAPI] would save \(payload.month): \(payload.totalCents) cents")
    }
}

/// Ready-to-use HTTP client for when the backend is live.
/// Sends `PUT {baseURL}/months/{month}` with the payload as JSON.
struct HTTPBudgetAPI: BudgetAPIService {
    let baseURL: URL
    var apiKey: String? = nil
    var session: URLSession = .shared

    func saveMonthlyTotal(_ payload: MonthlyTotalPayload) async throws {
        var request = URLRequest(url: baseURL.appending(path: "months/\(payload.month)"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey { request.setValue(apiKey, forHTTPHeaderField: "x-api-key") }
        request.httpBody = try JSONEncoder().encode(payload)

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}
