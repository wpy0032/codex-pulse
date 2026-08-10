import Foundation
import Darwin

/// 从 Codex CLI 自己使用的 App Server 读取官方账户额度和累计 Token。
///
/// 这里不读取或保存登录凭据。Codex App Server 负责使用用户已有的 ChatGPT 登录态，
/// Agent Pulse 只接收本次请求返回的额度字段。
struct CodexOfficialUsageReader: Sendable {
    func read() async -> CodexOfficialSnapshot? {
        if let live = await liveSnapshot() {
            Self.saveCache(live)
            return live
        }

        // App Server 的启动/联网可能偶发超时。展示最近一次官方成功结果，
        // 并在详情页明确标注时间，避免界面退化成没有含义的“快照”。
        return Self.loadCache()
    }

    private func liveSnapshot() async -> CodexOfficialSnapshot? {
        guard let responses = await CodexAppServerClient.request(
            methods: ["account/rateLimits/read", "account/usage/read"]
        ) else {
            return nil
        }

        guard let rateData = responses[2],
              let usageData = responses[3],
              let rateResponse = try? JSONDecoder().decode(
                RateLimitsResponse.self,
                from: rateData
              ),
              let usageResponse = try? JSONDecoder().decode(
                UsageResponse.self,
                from: usageData
              ) else {
            return nil
        }

        let rateLimits = rateResponse.rateLimitsByLimitId?["codex"] ?? rateResponse.rateLimits
        let windows = Self.windows(from: rateLimits)
        guard !windows.isEmpty || usageResponse.summary.lifetimeTokens != nil else {
            return nil
        }

        let daily = usageResponse.dailyUsageBuckets?.compactMap { bucket -> DailyTokenUsage? in
            guard let date = Self.dayFormatter.date(from: bucket.startDate) else { return nil }
            return DailyTokenUsage(day: date, tokens: bucket.tokens)
        } ?? []

        return CodexOfficialSnapshot(
            windows: windows,
            planType: rateLimits.planType,
            hasCredits: rateLimits.credits?.hasCredits,
            creditBalance: rateLimits.credits?.balance,
            lifetimeTokens: usageResponse.summary.lifetimeTokens,
            peakDailyTokens: usageResponse.summary.peakDailyTokens,
            dailyTokens: daily,
            fetchedAt: Date()
        )
    }

    private static let cacheKey = "agentpulse.codex.officialUsage.v1"
    private static let cacheMaxAge: TimeInterval = 7 * 24 * 60 * 60

    private static func saveCache(_ snapshot: CodexOfficialSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
    }

    private static func loadCache() -> CodexOfficialSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let snapshot = try? JSONDecoder().decode(CodexOfficialSnapshot.self, from: data),
              Date().timeIntervalSince(snapshot.fetchedAt) <= cacheMaxAge else {
            return nil
        }
        return snapshot.withCachedStatus()
    }

    private static func windows(from limits: RateLimitSnapshot) -> [CodexOfficialWindow] {
        var result: [CodexOfficialWindow] = []
        if let primary = limits.primary {
            result.append(CodexOfficialWindow(
                name: CodexUsageReader.windowName(minutes: primary.windowDurationMins ?? 0, fallback: "主要额度"),
                usedPercent: max(0, min(100, Double(primary.usedPercent))),
                resetsAt: primary.resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                detail: Self.windowDetail(primary)
            ))
        }
        if let secondary = limits.secondary {
            result.append(CodexOfficialWindow(
                name: CodexUsageReader.windowName(minutes: secondary.windowDurationMins ?? 0, fallback: "次要额度"),
                usedPercent: max(0, min(100, Double(secondary.usedPercent))),
                resetsAt: secondary.resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                detail: Self.windowDetail(secondary)
            ))
        }
        if let individual = limits.individualLimit {
            result.append(CodexOfficialWindow(
                name: "个人额度",
                usedPercent: max(0, min(100, 100 - Double(individual.remainingPercent))),
                resetsAt: Date(timeIntervalSince1970: TimeInterval(individual.resetsAt)),
                detail: "已用 \(individual.used) / \(individual.limit)"
            ))
        }
        return result
    }

    private static func windowDetail(_ window: RateLimitWindow) -> String {
        if let duration = window.windowDurationMins, duration > 0 {
            return "官方滚动窗口 \(duration) 分钟"
        }
        return "官方额度窗口"
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

struct CodexOfficialSnapshot: Codable, Sendable {
    let windows: [CodexOfficialWindow]
    let planType: String?
    let hasCredits: Bool?
    let creditBalance: String?
    let lifetimeTokens: Int?
    let peakDailyTokens: Int?
    let dailyTokens: [DailyTokenUsage]
    let fetchedAt: Date
    let isCached: Bool

    init(
        windows: [CodexOfficialWindow],
        planType: String?,
        hasCredits: Bool?,
        creditBalance: String?,
        lifetimeTokens: Int?,
        peakDailyTokens: Int?,
        dailyTokens: [DailyTokenUsage],
        fetchedAt: Date,
        isCached: Bool = false
    ) {
        self.windows = windows
        self.planType = planType
        self.hasCredits = hasCredits
        self.creditBalance = creditBalance
        self.lifetimeTokens = lifetimeTokens
        self.peakDailyTokens = peakDailyTokens
        self.dailyTokens = dailyTokens
        self.fetchedAt = fetchedAt
        self.isCached = isCached
    }

    func withCachedStatus() -> CodexOfficialSnapshot {
        CodexOfficialSnapshot(
            windows: windows,
            planType: planType,
            hasCredits: hasCredits,
            creditBalance: creditBalance,
            lifetimeTokens: lifetimeTokens,
            peakDailyTokens: peakDailyTokens,
            dailyTokens: dailyTokens,
            fetchedAt: fetchedAt,
            isCached: true
        )
    }
}

struct CodexOfficialWindow: Codable, Sendable {
    let name: String
    let usedPercent: Double
    let resetsAt: Date?
    let detail: String
}

private struct RateLimitsResponse: Decodable {
    let rateLimits: RateLimitSnapshot
    let rateLimitsByLimitId: [String: RateLimitSnapshot]?
}

private struct RateLimitSnapshot: Decodable {
    let primary: RateLimitWindow?
    let secondary: RateLimitWindow?
    let credits: CreditsSnapshot?
    let individualLimit: SpendControlLimitSnapshot?
    let planType: String?
}

private struct RateLimitWindow: Decodable {
    let usedPercent: Int
    let windowDurationMins: Int?
    let resetsAt: Int64?
}

private struct CreditsSnapshot: Decodable {
    let hasCredits: Bool
    let unlimited: Bool
    let balance: String?
}

private struct SpendControlLimitSnapshot: Decodable {
    let limit: String
    let remainingPercent: Int
    let resetsAt: Int64
    let used: String
}

private struct UsageResponse: Decodable {
    let summary: UsageSummary
    let dailyUsageBuckets: [UsageDayBucket]?
}

private struct UsageSummary: Decodable {
    let lifetimeTokens: Int?
    let peakDailyTokens: Int?
}

private struct UsageDayBucket: Decodable {
    let startDate: String
    let tokens: Int
}

private enum CodexAppServerClient {
    static func request(methods: [String]) async -> [Int: Data]? {
        await Task.detached(priority: .utility) {
            requestSynchronously(methods: methods)
        }.value
    }

    private static func requestSynchronously(methods: [String]) -> [Int: Data]? {
        guard let executable = codexExecutable() else { return nil }

        // App Server 可能在未登录或无法初始化时提前关闭 stdin；忽略 SIGPIPE，
        // 让读取器安全回退到本地会话快照，而不是让菜单栏应用被系统终止。
        signal(SIGPIPE, SIG_IGN)

        let process = Process()
        process.executableURL = executable
        process.arguments = ["app-server", "--listen", "stdio://"]

        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        let methodIDs = Set(methods.indices.map { $0 + 2 })
        let collector = ResponseCollector(expectedIDs: methodIDs.union([1]))
        output.fileHandleForReading.readabilityHandler = { handle in
            collector.append(handle.availableData)
        }

        do {
            try process.run()
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            return nil
        }

        writeLine(
            [
                "id": 1,
                "method": "initialize",
                "params": [
                    "clientInfo": [
                        "name": "agent-pulse",
                        "title": "Agent Pulse",
                        "version": "1.0.4"
                    ],
                    "capabilities": [
                        "experimentalApi": true,
                        "optOutNotificationMethods": [
                            "thread/started",
                            "thread/status/changed",
                            "account/updated"
                        ]
                    ]
                ]
            ],
            to: input.fileHandleForWriting
        )
        // 等初始化响应后再发送 initialized，避免慢机器上 0.25 秒固定延迟不够，
        // 导致请求被 App Server 丢弃，随后错误回退到本地快照。
        guard collector.waitForResponse(id: 1, timeout: 8) else {
            output.fileHandleForReading.readabilityHandler = nil
            input.fileHandleForWriting.closeFile()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            return nil
        }
        writeLine(["method": "initialized"], to: input.fileHandleForWriting)
        Thread.sleep(forTimeInterval: 0.05)
        for (index, method) in methods.enumerated() {
            writeLine(["id": index + 2, "method": method], to: input.fileHandleForWriting)
        }

        _ = collector.wait(timeout: 25)
        output.fileHandleForReading.readabilityHandler = nil
        input.fileHandleForWriting.closeFile()
        if process.isRunning { process.terminate() }
        process.waitUntilExit()

        return collector.snapshot()
    }

    private static func codexExecutable() -> URL? {
        let candidates = [
            "/Applications/ChatGPT.app/Contents/Resources/codex",
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex"
        ]
        return candidates
            .map(URL.init(fileURLWithPath:))
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private static func writeLine(_ object: [String: Any], to handle: FileHandle) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        var line = data
        line.append(0x0A)

        // FileHandle.write 在管道已关闭时会抛出不可捕获的 NSException；使用
        // POSIX write 让 EPIPE 成为普通失败，读取器随后走本地快照回退。
        line.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            var offset = 0
            while offset < line.count {
                let written = Darwin.write(
                    handle.fileDescriptor,
                    baseAddress.advanced(by: offset),
                    line.count - offset
                )
                if written > 0 {
                    offset += written
                } else if written < 0, errno == EINTR {
                    continue
                } else {
                    break
                }
            }
        }
    }
}

private final class ResponseCollector: @unchecked Sendable {
    private let lock = NSLock()
    private let expectedIDs: Set<Int>
    private let semaphore = DispatchSemaphore(value: 0)
    private var buffer = ""
    private(set) var responses: [Int: Data] = [:]

    init(expectedIDs: Set<Int>) {
        self.expectedIDs = expectedIDs
    }

    func append(_ data: Data) {
        guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
        lock.lock()
        buffer.append(chunk)
        let lines = buffer.split(separator: "\n", omittingEmptySubsequences: true)
        buffer = buffer.hasSuffix("\n") ? "" : String(lines.last ?? "")

        for line in lines {
            guard let lineData = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = object["id"] as? Int,
                  expectedIDs.contains(id) else { continue }
            if let result = object["result"],
               let resultData = try? JSONSerialization.data(withJSONObject: result) {
                responses[id] = resultData
            } else if object["error"] != nil {
                responses[id] = Data("{}".utf8)
            }
        }
        let isComplete = expectedIDs.isSubset(of: responses.keys)
        lock.unlock()

        if isComplete { semaphore.signal() }
    }

    func wait(timeout: TimeInterval) -> Bool {
        semaphore.wait(timeout: .now() + timeout) == .success
    }

    func waitForResponse(id: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            lock.lock()
            let received = responses[id] != nil
            lock.unlock()
            if received { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    func snapshot() -> [Int: Data] {
        lock.lock()
        defer { lock.unlock() }
        return responses
    }
}
