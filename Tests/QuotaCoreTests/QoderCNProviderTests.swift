import Foundation
import XCTest
@testable import QuotaCore

final class QoderCNProviderTests: XCTestCase {
    func testSnapshotIdentifiesTheAccountForItsCredits() throws {
        let usage = try decode(#"{"userId":"current","totalUsagePercentage":30}"#)
        let decoder = JSONDecoder()
        let profile = try decoder.decode(QoderCNProvider.AccountInfo.self,
            from: Data(#"{"userId":"current","email":" pat@example.com ","name":"Pat"}"#.utf8))
        let nameOnly = try decoder.decode(QoderCNProvider.AccountInfo.self,
            from: Data(#"{"userId":"current","email":" ","name":"Pat"}"#.utf8))
        let other = try decoder.decode(QoderCNProvider.AccountInfo.self,
            from: Data(#"{"userId":"other","email":"other@example.com"}"#.utf8))

        XCTAssertEqual(try QoderCNProvider.snapshot(from: usage, account: profile).account, "pat@example.com")
        XCTAssertEqual(try QoderCNProvider.snapshot(from: usage, account: nameOnly).account, "Pat")
        XCTAssertNil(try QoderCNProvider.snapshot(from: usage, account: other).account)
        let anonymous = try QoderCNProvider.snapshot(from: usage)
        XCTAssertNil(anonymous.account)
        XCTAssertEqual(anonymous.headlinePercent, 30)
    }

    func testCreditsKeepTheAccountsSeparateAndUseActualBucketCounts() throws {
        let usage = try decode("""
        {
          "userType": "personal_professional",
          "expiresAt": 1798156800000,
          "userQuota": {"total": 200, "used": 12.5, "percentage": 6, "unit": "credits", "expiresAt": 1798156800000},
          "addOnQuota": {"total": 50, "remaining": 45},
          "orgResourcePackage": {"cap": 1000, "used": 250, "available": true},
          "dedicatedResourcePackages": [
            {"displayLabels": [{"dimension": "title", "value": "Bonus"}], "total": 100, "used": 1, "available": true},
            {"total": 100, "used": 20, "available": false}
          ]
        }
        """)
        let snapshot = try QoderCNProvider.snapshot(from: usage)

        XCTAssertEqual(snapshot.planName, "Personal Professional")
        XCTAssertEqual(snapshot.windows.compactMap(\.usedPercent), [6.25, 10, 25, 1])
        XCTAssertEqual(snapshot.windows.first { $0.title == "Bonus" }?.usedPercent, 1)
        XCTAssertNil(snapshot.windows.first?.expiresAt)
        XCTAssertNil(snapshot.windows.first?.resetsAt)
        XCTAssertEqual(ProviderRegistry.make(.qoderCN).id, .qoderCN)
        XCTAssertEqual(ProviderRegistry.make(.qoder).id, .qoder)
    }

    func testEnterpriseSubscriptionAndPackageShowTheirOwnExpiryTimes() throws {
        let usage = try decode("""
        {
          "userType": "enterprise",
          "expiresAt": 1797696000000,
          "orgResourcePackage": {"cap": 15000, "used": 4000, "available": true},
          "dedicatedResourcePackages": [
            {"displayLabels": [{"dimension": "title", "value": "Bonus"}], "total": 1000, "used": 1, "expiresAt": 1797523139000}
          ]
        }
        """)
        let reading = try QoderCNProvider.snapshot(from: usage)
        let snapshot = try JSONDecoder().decode(UsageSnapshot.self, from: JSONEncoder().encode(reading))
        let organization = try XCTUnwrap(snapshot.windows.first { $0.title == L10n.t("Organization Credits", "组织 Credits") })
        let pack = try XCTUnwrap(snapshot.windows.first { $0.title == "Bonus" })
        XCTAssertEqual(organization.expiresAt, Date(timeIntervalSince1970: 1797696000))
        XCTAssertEqual(pack.expiresAt, Date(timeIntervalSince1970: 1797523139))
        let refreshTime = try XCTUnwrap(organization.expiryText)
        let packageExpiry = try XCTUnwrap(pack.expiryText)
        XCTAssertEqual(organization.expiryLabel, L10n.t("Refreshes \(refreshTime)", "\(refreshTime) 刷新"))
        XCTAssertEqual(pack.expiryLabel, L10n.t("Expires \(packageExpiry)", "\(packageExpiry) 到期"))
        XCTAssertTrue(snapshot.windows.allSatisfy { $0.resetsAt == nil })
        XCTAssertFalse(snapshot.windows.contains { $0.id == QoderCNProvider.subscriptionExpiryWindowID })
        XCTAssertTrue(snapshot.upFrontWindows(for: .qoderCN).contains { $0.id == organization.id })
    }

    func testSubscriptionExpiryKeepsItsOwnRowWhenTheOrganizationHasADifferentExpiry() throws {
        let usage = try decode("""
        {
          "userType": "enterprise",
          "expiresAt": 1797696000000,
          "orgResourcePackage": {"cap": 15000, "used": 4000, "expiresAt": 1797523139000}
        }
        """)
        let snapshot = try QoderCNProvider.snapshot(from: usage)
        XCTAssertEqual(snapshot.windows.first?.expiresAt, Date(timeIntervalSince1970: 1797523139))
        XCTAssertEqual(
            snapshot.windows.first { $0.id == QoderCNProvider.subscriptionExpiryWindowID }?.expiresAt,
            Date(timeIntervalSince1970: 1797696000))
    }

    func testOnlyAReportedPercentageCanStandInForMissingCounts() throws {
        let partial = try decode(#"{"totalUsagePercentage":0.4,"userQuota":{"total":500}}"#)
        let snapshot = try QoderCNProvider.snapshot(from: partial)
        XCTAssertEqual(snapshot.windows.map(\.usedPercent), [0.4])
        XCTAssertNil(snapshot.windows.first?.detail)
        let missing = try decode(#"{"userType":"free","userQuota":{"total":500}}"#)
        XCTAssertThrowsError(try QoderCNProvider.snapshot(from: missing)) { error in
            guard case ProviderError.usageUnavailable = error else { return XCTFail("Got \(error)") }
        }
    }

    func testTodayReadsCustomModelTokensAndDeduplicatesForkedAndStreamingRecords() throws {
        let folder = try transcripts()
        try put([
            row("request-a", at: "2026-12-07T15:59:59Z", input: 900, output: 100),
            row("request-b", at: "2026-12-07T16:00:00Z", input: 12, output: 1),
            row("request-b", at: "2026-12-07T16:00:01Z", input: 12, output: 4, cacheRead: 5),
            row("request-c", at: "2026-12-08T01:00:00Z", input: 10, output: 2),
            row("request-future", at: "2026-12-08T23:00:00Z", input: 200, output: 100),
        ], at: folder.appendingPathComponent("session.jsonl"))
        let subagents = folder.appendingPathComponent("subagents")
        try FileManager.default.createDirectory(at: subagents, withIntermediateDirectories: true)
        try put([
            row("request-b", at: "2026-12-07T16:00:01Z", input: 12, output: 4, cacheRead: 5),
            row("cached", at: "2026-12-08T01:30:00Z", input: 0, output: 0, cacheRead: 18),
            #"{"type":"assistant""#,
        ], at: subagents.appendingPathComponent("agent.jsonl"))

        let tokens = try readTokens(folder)
        XCTAssertEqual(tokens, QoderCNProvider.LocalTokens(input: 22, output: 6, cacheRead: 23, cacheWrite: 0))
    }

    func testHostedModelZeroCountsAreUnavailableAndStayOffTheQuotaMeter() throws {
        let folder = try transcripts()
        try put([row("hosted", at: "2026-12-08T01:00:00Z", input: 0, output: 0)],
                at: folder.appendingPathComponent("session.jsonl"))

        let tokens = try readTokens(folder)
        XCTAssertNil(tokens)
        let tokenWindow = QoderCNProvider.tokenWindow(tokens)
        XCTAssertFalse(tokenWindow.detail?.isEmpty ?? true)
        XCTAssertNil(tokenWindow.usedPercent)

        var snapshot = try QoderCNProvider.snapshot(from: decode(#"{"totalUsagePercentage":30}"#))
        snapshot.windows.append(tokenWindow)
        XCTAssertEqual(snapshot.headlinePercent, 30)
        XCTAssertTrue(snapshot.upFrontWindows(for: .qoderCN).contains { $0.id == QoderCNProvider.localTokenWindowID })
    }

    private func decode(_ text: String) throws -> QoderCNProvider.AccountUsage {
        try JSONDecoder().decode(QoderCNProvider.AccountUsage.self, from: Data(text.utf8))
    }

    private func transcripts() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func put(_ lines: [String], at url: URL) throws {
        try Data(lines.joined(separator: "\n").utf8).write(to: url)
        let modificationDate = try XCTUnwrap(Dates.parseISO("2026-12-08T02:00:00Z"))
        try FileManager.default.setAttributes([.modificationDate: modificationDate], ofItemAtPath: url.path)
    }

    private func readTokens(_ folder: URL) throws -> QoderCNProvider.LocalTokens? {
        var shanghai = Calendar(identifier: .gregorian)
        shanghai.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let now = try XCTUnwrap(Dates.parseISO("2026-12-08T03:00:00Z"))
        return QoderCNProvider.localTokens(in: folder, asOf: now, calendar: shanghai)
    }

    private func row(_ id: String, at timestamp: String, input: Int, output: Int, cacheRead: Int = 0) -> String {
        """
        {"type":"assistant","timestamp":"\(timestamp)","message":{"usage":{"request_id":"\(id)","input_tokens":\(input),"output_tokens":\(output),"cache_read_input_tokens":\(cacheRead),"credits":1.2}}}
        """
    }
}
