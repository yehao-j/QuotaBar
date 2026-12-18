import Foundation
import QuotaModel

/// The billing period belongs to the account, independently of the quota
/// windows, API credits and lifetime of the CLI sign-in.
actor CodexSubscriptions {
    static let shared = CodexSubscriptions()

    private var entries: [String: (subscription: CodexSubscription?, retryAt: Date)] = [:]

    func read(
        plan: String?, account: String?, headers: [String: String],
        now: Date = .now, send: HTTPSend = HTTP.live
    ) async -> CodexSubscription? {
        guard plan == "Plus", let account, !account.isEmpty else { return nil }
        if let entry = entries[account], now < entry.retryAt { return entry.subscription }

        let url = URL(string: "https://chatgpt.com/backend-api/subscriptions")!
            .appending(queryItems: [URLQueryItem(name: "account_id", value: account)])
        let response = try? await send("GET", url, headers, nil, 4).requireOK()
        let subscription = response.flatMap { Self.parse($0.data, now: now) }
        // Check again at the start of the next period even if we just read
        // this one. Retry a missing reading sooner.
        let retryAt = subscription.map { min($0.activeUntil, now.addingTimeInterval(3600)) }
            ?? now.addingTimeInterval(300)
        entries[account] = (subscription, retryAt)
        return subscription
    }

    static func parse(_ data: Data, now: Date) -> CodexSubscription? {
        struct Body: Decodable {
            let planType: String?
            let isActive: Bool?
            let activeUntil: String
            let willRenew: Bool?
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let body = try? decoder.decode(Body.self, from: data),
              body.isActive != false, body.planType == nil || body.planType?.lowercased() == "plus",
              let date = Dates.parseISO(body.activeUntil), date > now
        else { return nil }
        return CodexSubscription(activeUntil: date, willRenew: body.willRenew)
    }
}
