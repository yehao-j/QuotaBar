import Darwin
import Foundation

/// Qoder CN uses its own CLI sign-in and account quota, with local token
/// statistics from the CN client's transcripts.
public struct QoderCNProvider: QuotaProvider {
    public let id = ProviderID.qoderCN

    public init() {}

    static let localTokenWindowID = "local-tokens-today"
    static let subscriptionExpiryWindowID = "subscription-expiry"
    private static let source = "Qoder CN CLI"
    private static let sdkVersion = "1.0.61"

    public func isConfigured(config: ConfigStore) -> Bool {
        guard Self.executable() != nil else { return false }
        return Self.accessToken() != nil || FileManager.default.fileExists(
            atPath: Self.configDirectory().appendingPathComponent(".auth/user").path)
    }

    public func sourceInfo(config: ConfigStore) -> ProviderSourceInfo? {
        guard isConfigured(config: config) else { return nil }
        return ProviderSourceInfo(
            summary: Self.accessToken() == nil
                ? L10n.t("Qoder CN CLI sign-in on this Mac", "Qoder CN CLI 本机登录")
                : L10n.t("Qoder CN access token from the environment", "Qoder CN 环境变量访问令牌"),
            note: L10n.t(
                "Account Credits are read from Qoder CN. The token count covers local sessions that report tokens, such as custom models.",
                "账号 Credits 来自 Qoder CN。Token 统计涵盖本机有上报计数的会话，例如自定义模型。"))
    }

    public func fetch(config: ConfigStore) async throws -> UsageSnapshot {
        guard let executable = Self.executable() else {
            throw ProviderError.notConfigured(hint: id.setupHint)
        }
        let token = Self.accessToken()
        let directory = Self.configDirectory()
        return try await Task.detached(priority: .utility) {
            let (usage, account) = try Self.readUsage(executable: executable, accessToken: token)
            var snapshot = try Self.snapshot(from: usage, account: account)
            let local = Self.localTokens(in: directory.appendingPathComponent("projects"), asOf: snapshot.fetchedAt)
            snapshot.windows.append(Self.tokenWindow(local))
            return snapshot
        }.value
    }

    private static func configDirectory() -> URL {
        if let path = ProcessInfo.processInfo.environment["QODERCN_CONFIG_DIR"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".qoder-cn", isDirectory: true)
    }

    private static func accessToken() -> String? {
        let token = ProcessInfo.processInfo.environment["QODERCN_PERSONAL_ACCESS_TOKEN"]
        return token?.isEmpty == false ? token : nil
    }

    private static func executable() -> String? {
        let environment = ProcessInfo.processInfo.environment
        let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let standard = ToolRunner.searchPaths + path
        let candidates = [
            environment["QODERCN_PATH"],
            "\(home)/.qoder-cn/bin/qoderclicn/qoderclicn",
        ].compactMap { $0 } + standard.map { "\($0)/qoderclicn" }
            + (["\(home)/.qoder-cn/entry"] + standard).map { "\($0)/qodercn" }
        return candidates.first {
            $0.hasPrefix("/") && FileManager.default.isExecutableFile(atPath: $0)
        }
    }

    // MARK: - Account credits

    struct AccountUsage: Decodable {
        let userId: String?
        let userType: String?
        let totalUsagePercentage: Double?
        let isQuotaExceeded: Bool?
        let expiresAt: Double?
        let userQuota: Bucket?
        let addOnQuota: Bucket?
        let orgResourcePackage: Bucket?
        let dedicatedResourcePackages: [Bucket]?
    }

    struct AccountInfo: Decodable {
        let userId: String?
        let email: String?
        let name: String?

        func label(for usageUserID: String?) -> String? {
            if let usageUserID = ProviderJSON.string(usageUserID),
               let userID = ProviderJSON.string(userId), usageUserID != userID {
                return nil
            }
            return ProviderJSON.string(email) ?? ProviderJSON.string(name)
        }
    }

    struct Bucket: Decodable {
        struct DisplayLabel: Decodable {
            let dimension: String?
            let value: String?
            let valueI18n: [String: String]?
        }

        let displayLabels: [DisplayLabel]?
        let total: Double?
        let cap: Double?
        let used: Double?
        let remaining: Double?
        let percentage: Double?
        let unit: String?
        let available: Bool?
        let expiresAt: Double?

        var packageTitle: String {
            let title = displayLabels?.first { $0.dimension == "title" }
            let fallback = L10n.t("Resource pack", "专属资源包")
            let english = title?.valueI18n?["en-US"] ?? title?.value ?? fallback
            let chinese = title?.valueI18n?["zh-CN"] ?? title?.value ?? fallback
            return L10n.t(english, chinese)
        }

        func window(_ title: String) -> UsageWindow? {
            guard available != false else { return nil }
            let total = (total ?? cap).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            let used = used ?? total.flatMap { total in remaining.map { max(0, total - $0) } }
            let percent = if let total, let used { used / total * 100 } else { percentage }
            guard let percent, percent.isFinite else { return nil }

            let detail: String?
            if let used, used.isFinite, let total {
                let unit = unit.flatMap { $0.lowercased() == "credits" || $0.isEmpty ? nil : $0 } ?? "Credits"
                detail = "\(Self.format(used)) / \(Self.format(total)) \(unit)"
            } else {
                detail = nil
            }
            return UsageWindow(title: title, usedPercent: percent, detail: detail, expiresAt: Dates.parseEpoch(expiresAt))
        }

        private static func format(_ number: Double) -> String {
            number.formatted(.number.precision(.fractionLength(0...3)))
        }
    }

    static func snapshot(from usage: AccountUsage, account: AccountInfo? = nil) throws -> UsageSnapshot {
        let subscriptionExpiry = Dates.parseEpoch(usage.expiresAt)
        var planWindow = usage.userQuota?.window(L10n.t("Plan Credits", "套餐 Credits"))
        if planWindow?.expiresAt == subscriptionExpiry { planWindow?.expiresAt = nil }

        var organizationWindow = usage.orgResourcePackage?.window(L10n.t("Organization Credits", "组织 Credits"))
        var standaloneExpiry = subscriptionExpiry
        if let subscriptionExpiry, var window = organizationWindow,
           window.expiresAt == nil || window.expiresAt == subscriptionExpiry {
            window.expiresAt = subscriptionExpiry
            window.showsExpiryAsRefresh = true
            organizationWindow = window
            standaloneExpiry = nil
        }
        var windows = [
            planWindow,
            usage.addOnQuota?.window(L10n.t("Add-on Credits", "加购 Credits")),
            organizationWindow,
        ].compactMap { $0 }
        for pack in usage.dedicatedResourcePackages ?? [] {
            if let window = pack.window(pack.packageTitle) { windows.append(window) }
        }
        if windows.isEmpty {
            let percent = usage.isQuotaExceeded == true ? 100 : usage.totalUsagePercentage
            if let percent, percent.isFinite {
                windows.append(UsageWindow(title: L10n.t("Account Credits", "账号 Credits"), usedPercent: percent))
            }
        }
        if let standaloneExpiry {
            var window = UsageWindow(title: L10n.t("Subscription Expiry", "订阅到期"), expiresAt: standaloneExpiry)
            window.id = subscriptionExpiryWindowID
            windows.append(window)
        }
        guard !windows.isEmpty else { throw usageUnavailable }
        let plan = usage.userType?.split(separator: "_").map { $0.capitalized }.joined(separator: " ")
        return UsageSnapshot(planName: plan?.isEmpty == false ? plan : nil,
                             account: account?.label(for: usage.userId), windows: windows, source: source)
    }

    private static var usageUnavailable: ProviderError {
        .usageUnavailable(L10n.t(
            "Qoder CN did not return account Credits. Check Usage in Qoder CN and try again.",
            "Qoder CN 未返回账号 Credits。请在 Qoder CN 中查看用量后重试。"))
    }

    // MARK: - Qoder Agent SDK CLI transport

    private struct Reply: Decodable {
        let requestID: String
        let subtype: String
        let code: String?
        let error: String?
        let response: Payload?

        enum CodingKeys: String, CodingKey {
            case requestID = "request_id"
            case subtype, code, error, response
        }
    }

    private struct Payload: Decodable {
        let usage: AccountUsage?
        let account: AccountInfo?
    }

    private struct Frame: Decodable {
        let type: String
        let response: Reply?
    }

    private static func readUsage(executable: String, accessToken: String?) throws -> (AccountUsage, AccountInfo?) {
        // This is the SDK daemon's account-level getUsageInfo command. It
        // requires neither an agent session nor a user message.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["--sdk"]
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.environment = ToolRunner.environment(overrides: [
            "QODER_AGENT_SDK_DAEMON": "1",
            "QODER_AGENT_SDK_ENTRYPOINT": "sdk-ts",
            "QODER_AGENT_SDK_VERSION": sdkVersion,
        ])
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        let writer = input.fileHandleForWriting
        let reader = output.fileHandleForReading
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        defer {
            try? writer.close()
            try? reader.close()
            if process.isRunning { process.terminate() }
        }
        do { try process.run() } catch {
            throw ProviderError.notConfigured(hint: ProviderID.qoderCN.setupHint)
        }

        var buffer = Data()
        let deadline = DispatchTime.now() + .seconds(15)
        func request(_ method: String, parameters: [String: Any] = [:], until: DispatchTime = deadline) throws -> Reply {
            let frame: [String: Any] = [
                "type": "control_request", "request_id": method,
                "request": parameters.merging(["type": "daemon.\(method)"]) { _, type in type },
            ]
            var data = try JSONSerialization.data(withJSONObject: frame)
            data.append(10)
            do { try writer.write(contentsOf: data) } catch {
                throw ProviderError.unavailable(ProviderID.qoderCN.setupHint)
            }
            let decoder = JSONDecoder()
            while DispatchTime.now() < until {
                while let index = buffer.firstIndex(of: 10) {
                    let line = Data(buffer[..<index])
                    buffer.removeSubrange(...index)
                    guard let frame = try? decoder.decode(Frame.self, from: line),
                          frame.type == "control_response", let reply = frame.response,
                          reply.requestID == method else { continue }
                    return reply
                }
                let now = DispatchTime.now().uptimeNanoseconds
                let end = until.uptimeNanoseconds
                guard now < end else { break }
                let timeout = Int32((end - now + 999_999) / 1_000_000)
                var descriptor = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
                let ready = poll(&descriptor, 1, timeout)
                if ready < 0 && errno == EINTR { continue }
                guard ready > 0 else { break }
                var chunk = [UInt8](repeating: 0, count: 4096)
                let count = Darwin.read(reader.fileDescriptor, &chunk, chunk.count)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else {
                    throw ProviderError.unavailable(ProviderID.qoderCN.setupHint)
                }
                buffer.append(contentsOf: chunk.prefix(count))
                guard buffer.count <= 1_048_576 else { throw ProviderError.badResponse }
            }
            throw ProviderError.unavailable(L10n.t(
                "Qoder CN CLI did not respond in time. Update the CLI and try again.",
                "Qoder CN CLI 响应超时。请更新 CLI 后重试。"))
        }

        let auth = accessToken.map { ["type": "accessToken", "accessToken": $0] } ?? ["type": "qodercli"]
        let startup = try request("initialize", parameters: [
            "sdk_version": sdkVersion, "daemon_protocol_version": 2,
            "capabilities": ["multi_session_v2"], "auth": auth,
        ])
        guard startup.subtype == "success" else {
            throw ProviderError.unavailable(ProviderID.qoderCN.setupHint)
        }

        let reply = try request("get_usage_info")
        defer { _ = try? request("shutdown", until: .now() + .milliseconds(500)) }
        guard reply.subtype == "success" else {
            switch reply.code {
            case "AUTH_REQUIRED", "DAEMON_AUTH_REQUIRED", "AUTH_UNAUTHORIZED":
                throw ProviderError.signedOut(ProviderID.qoderCN.setupHint)
            case "DAEMON_COMMAND_FAILED" where reply.error?.contains("daemon auth is not initialized") == true:
                throw ProviderError.signedOut(ProviderID.qoderCN.setupHint)
            default:
                throw usageUnavailable
            }
        }
        guard let usage = reply.response?.usage else { throw usageUnavailable }
        // Keep the quota reading if this CLI cannot provide account details.
        let identity = try? request("account_info", until: min(deadline, .now() + .seconds(1)))
        let account = identity?.subtype == "success" ? identity?.response?.account : nil
        return (usage, account)
    }

    // MARK: - Local tokens

    private struct TranscriptRow: Decodable {
        struct Message: Decodable {
            let id: String?
            let usage: Usage?
        }
        struct Usage: Decodable {
            let requestId: String?
            let inputTokens: Int
            let outputTokens: Int
            let cacheReadInputTokens: Int?
            let cacheCreationInputTokens: Int?
        }
        let type: String
        let timestamp: String?
        let uuid: String?
        let message: Message?
    }

    struct LocalTokens: Equatable {
        let input: Int
        let output: Int
        let cacheRead: Int
        let cacheWrite: Int
    }

    static func tokenWindow(_ tokens: LocalTokens?) -> UsageWindow {
        let detail: String
        var note = L10n.t(
            "Counts reported in Qoder CN sessions on this Mac. Hosted models may provide only Credits.",
            "统计本机 Qoder CN 会话实际记录的计数。托管模型可能只提供 Credits。")
        if let tokens {
            detail = L10n.t("In \(QuotaFormat.compact(tokens.input)) · Out \(QuotaFormat.compact(tokens.output))",
                            "输入 \(QuotaFormat.compact(tokens.input)) · 输出 \(QuotaFormat.compact(tokens.output))")
            note += "\n" + L10n.t(
                "Input \(tokens.input.formatted()) · Output \(tokens.output.formatted()) · Cache read \(tokens.cacheRead.formatted()) · Cache write \(tokens.cacheWrite.formatted())",
                "输入 \(tokens.input.formatted()) · 输出 \(tokens.output.formatted()) · 缓存读取 \(tokens.cacheRead.formatted()) · 缓存写入 \(tokens.cacheWrite.formatted())")
        } else {
            detail = L10n.t("No counts reported", "暂无可用计数")
        }
        var window = UsageWindow(title: L10n.t("Local Tokens Today", "本机今日 Tokens"), detail: detail, note: note)
        window.id = localTokenWindowID
        return window
    }

    static func localTokens(in projects: URL, asOf now: Date, calendar: Calendar = .current) -> LocalTokens? {
        let start = calendar.startOfDay(for: now)
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        guard let files = FileManager.default.enumerator(
            at: projects, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else { return nil }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        var calls: [String: LocalTokens] = [:]
        for case let file as URL in files where file.pathExtension == "jsonl" {
            guard let info = try? file.resourceValues(forKeys: keys),
                  info.isRegularFile == true, let modified = info.contentModificationDate, modified >= start,
                  let data = try? Data(contentsOf: file) else { continue }

            for line in data.split(separator: 10) {
                guard let row = try? decoder.decode(TranscriptRow.self, from: Data(line)), row.type == "assistant",
                      let time = row.timestamp.flatMap(Dates.parseISO), time >= start, time <= now,
                      let usage = row.message?.usage, usage.inputTokens >= 0, usage.outputTokens >= 0,
                      let key = [usage.requestId, row.message?.id, row.uuid].compactMap({ $0 }).first(where: { !$0.isEmpty })
                else { continue }

                let cacheRead = max(0, usage.cacheReadInputTokens ?? 0)
                let cacheWrite = max(0, usage.cacheCreationInputTokens ?? 0)
                // Hosted Qoder models can log Credits and four zero token
                // fields for a real request. Only count reported usage.
                guard usage.inputTokens > 0 || usage.outputTokens > 0 || cacheRead > 0 || cacheWrite > 0 else { continue }

                // A request may appear in more than one transcript after a
                // fork, or be recorded at several points while it streams.
                let prior = calls[key]
                calls[key] = LocalTokens(
                    input: max(prior?.input ?? 0, usage.inputTokens),
                    output: max(prior?.output ?? 0, usage.outputTokens),
                    cacheRead: max(prior?.cacheRead ?? 0, cacheRead),
                    cacheWrite: max(prior?.cacheWrite ?? 0, cacheWrite))
            }
        }
        guard !calls.isEmpty else { return nil }

        var input = 0, output = 0, cacheRead = 0, cacheWrite = 0
        for call in calls.values {
            let (nextInput, inputOverflow) = input.addingReportingOverflow(call.input)
            let (nextOutput, outputOverflow) = output.addingReportingOverflow(call.output)
            let (nextCacheRead, cacheReadOverflow) = cacheRead.addingReportingOverflow(call.cacheRead)
            let (nextCacheWrite, cacheWriteOverflow) = cacheWrite.addingReportingOverflow(call.cacheWrite)
            guard !inputOverflow, !outputOverflow, !cacheReadOverflow, !cacheWriteOverflow else { return nil }
            input = nextInput
            output = nextOutput
            cacheRead = nextCacheRead
            cacheWrite = nextCacheWrite
        }
        return LocalTokens(input: input, output: output, cacheRead: cacheRead, cacheWrite: cacheWrite)
    }
}
