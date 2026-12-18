import XCTest
@testable import QuotaCore

final class CodexSubscriptionsTests: XCTestCase {
    private let now = Dates.parseISO("2026-12-18T00:00:00Z")!

    func testPeriodAndRenewalLabels() throws {
        let original = L10n.override
        defer { L10n.override = original }
        let data = Data(#"{"plan_type":"plus","is_active":true,"active_until":"2026-12-20T11:00:00+08:00","will_renew":true}"#.utf8)
        let period = try XCTUnwrap(CodexSubscriptions.parse(data, now: now))
        XCTAssertEqual(period.activeUntil, now.addingTimeInterval(51 * 3600))
        L10n.override = .en
        XCTAssertEqual(period.countdown(now: now), "Renews in 2d 3h")
        XCTAssertNil(period.countdown(now: period.activeUntil))

        L10n.override = .zhHans
        XCTAssertEqual(period.countdown(now: now), "2 天 3 小时后续费")
        let ending = Data(#"{"active_until":"2026-12-18T03:20:00.000Z","will_renew":false}"#.utf8)
        XCTAssertEqual(CodexSubscriptions.parse(ending, now: now)?.countdown(now: now), "3 小时 20 分后到期")
        let unknown = Data(#"{"active_until":"2026-12-18T00:45:00Z"}"#.utf8)
        XCTAssertEqual(CodexSubscriptions.parse(unknown, now: now)?.countdown(now: now), "本期还剩 45 分钟")
    }

    func testIgnoresMissingInvalidPastAndInactivePeriods() {
        for body in [
            #"{"exp":2000000000,"reset_at":2000000000}"#,
            #"{"active_until":null}"#,
            #"{"active_until":"bad"}"#,
            #"{"active_until":"2026-12-17T00:00:00Z"}"#,
            #"{"is_active":false,"active_until":"2027-01-01T00:00:00Z"}"#,
            #"{"plan_type":"free","active_until":"2027-01-01T00:00:00Z"}"#,
        ] {
            XCTAssertNil(CodexSubscriptions.parse(Data(body.utf8), now: now), body)
        }
    }

    func testOnlyReadsPlusAndCachesPerAccountUntilPeriodEnds() async {
        let client = CodexSubscriptions()
        let unexpected: HTTPSend = { _, _, _, _, _ in
            XCTFail("Unexpected subscription request")
            throw ProviderError.badResponse
        }
        let initial: HTTPSend = { method, url, headers, _, _ in
            XCTAssertEqual(method, "GET")
            XCTAssertEqual(url.absoluteString, "https://chatgpt.com/backend-api/subscriptions?account_id=a")
            XCTAssertEqual(headers["ChatGPT-Account-Id"], "a")
            return HTTPResponse(status: 200, data: Data(#"{"active_until":"2026-12-18T00:01:00Z","will_renew":true}"#.utf8))
        }
        let headers = ["ChatGPT-Account-Id": "a"]
        let first = await client.read(plan: "Plus", account: "a", headers: headers, now: now, send: initial)
        XCTAssertNotNil(first)
        let cached = await client.read(plan: "Plus", account: "a", headers: headers, now: now.addingTimeInterval(59), send: unexpected)
        XCTAssertEqual(cached, first)
        let free = await client.read(plan: "Free", account: "a", headers: headers, now: now, send: unexpected)
        XCTAssertNil(free)
        let missing = await client.read(plan: "Plus", account: nil, headers: [:], now: now, send: unexpected)
        XCTAssertNil(missing)
        let other = await client.read(plan: "Plus", account: "b", headers: [:], now: now) { _, _, _, _, _ in
            HTTPResponse(status: 403, data: Data())
        }
        XCTAssertNil(other)
        let expired = await client.read(plan: "Plus", account: "a", headers: headers, now: now.addingTimeInterval(60)) { _, _, _, _, _ in
            throw ProviderError.badResponse
        }
        XCTAssertNil(expired)
    }
}
