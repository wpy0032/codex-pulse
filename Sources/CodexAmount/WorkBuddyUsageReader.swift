import Foundation

/// 读取 WorkBuddy(CodeBuddy) 的真实积分余额。
/// 余额仅存在于云端：POST https://www.codebuddy.cn/v2/billing/meter/get-user-resource
/// 鉴权 token 与 X-User-Id 从最新的主进程日志解析（token 长效）。
/// 余额 = 返回 Accounts[] 各项 CycleCapacityRemain 之和。
struct WorkBuddyUsageReader: AgentUsageReader {
    let id: AgentID = .workbuddy

    private let homeDir: URL
    private let endpoint = URL(string: "https://www.codebuddy.cn/v2/billing/meter/get-user-resource")!

    init(homeDir: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".workbuddy", isDirectory: true)) {
        self.homeDir = homeDir
    }

    func read() async -> AgentUsage? {
        guard FileManager.default.fileExists(atPath: homeDir.path) else { return nil }

        guard let auth = latestAuth() else {
            return AgentUsage(
                id: id,
                quotas: [],
                subtitle: "已安装 · 需登录后刷新",
                source: "CodeBuddy 云端接口",
                needsNetwork: true,
                note: "未从本地日志找到有效凭据，请打开一次 WorkBuddy 后再刷新。"
            )
        }

        do {
            let resource = try await fetchResource(auth: auth)
            let remain = resource.accounts.reduce(0.0) { $0 + ($1.cycleCapacityRemain ?? 0) }
            let used = resource.accounts.reduce(0.0) { $0 + ($1.capacityUsed ?? 0) }
            let balanceText = remain.formatted(.number.precision(.fractionLength(0...2)))

            return AgentUsage(
                id: id,
                plan: "CodeBuddy",
                planAutoDetected: true,
                quotas: [
                    AgentQuota(
                        name: "积分余额",
                        usedPercent: nil,
                        detail: "本周期已消耗 \(used.formatted(.number.precision(.fractionLength(0)))) credits",
                        creditsText: balanceText
                    )
                ],
                subtitle: "积分余额 \(balanceText) · 实时",
                source: "CodeBuddy 云端接口（实时）",
                needsNetwork: true
            )
        } catch {
            return AgentUsage(
                id: id,
                plan: "CodeBuddy",
                quotas: [],
                subtitle: "已安装 · 余额获取失败",
                source: "CodeBuddy 云端接口",
                needsNetwork: true,
                note: "联网获取余额失败：\(error.localizedDescription)"
            )
        }
    }

    // MARK: - Network

    private func fetchResource(auth: Auth) async throws -> ResourceData {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(auth.token)", forHTTPHeaderField: "Authorization")
        request.setValue(auth.userId, forHTTPHeaderField: "X-User-Id")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.code == 0, let accounts = envelope.data?.response?.data?.accounts else {
            throw URLError(.cannotParseResponse)
        }
        return ResourceData(accounts: accounts)
    }

    // MARK: - Token from logs

    private struct Auth { let token: String; let userId: String }

    private func latestAuth() -> Auth? {
        let logsRoot = homeDir.appendingPathComponent("logs", isDirectory: true)
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: logsRoot,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var candidates: [(url: URL, date: Date)] = []
        for case let url as URL in enumerator {
            guard url.lastPathComponent.hasPrefix("workbuddyMainThread"),
                  url.pathExtension == "log" else { continue }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            candidates.append((url, date))
        }

        for (url, _) in candidates.sorted(by: { $0.date > $1.date }).prefix(3) {
            if let auth = parseAuth(fromLogAt: url) { return auth }
        }
        return nil
    }

    private func parseAuth(fromLogAt url: URL) -> Auth? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        // 只读尾部，token 头总是最新地在文末附近。
        let tailBytes = 4 * 1_024 * 1_024
        let size = (try? handle.seekToEnd()) ?? 0
        let offset = size > UInt64(tailBytes) ? size - UInt64(tailBytes) : 0
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readToEnd(),
              let text = String(data: data, encoding: .utf8) else { return nil }

        guard let token = Self.lastMatch(in: text, pattern: "\"Authorization\":\"Bearer ([A-Za-z0-9._-]+)\""),
              let userId = Self.lastMatch(in: text, pattern: "\"X-User-Id\":\"([0-9a-fA-F-]{8,})\"") else {
            return nil
        }
        return Auth(token: token, userId: userId)
    }

    private static func lastMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, range: range)
        guard let last = matches.last, last.numberOfRanges > 1,
              let captured = Range(last.range(at: 1), in: text) else { return nil }
        return String(text[captured])
    }

    // MARK: - Decodables

    private struct ResourceData { let accounts: [Account] }

    private struct Envelope: Decodable {
        let code: Int
        let data: DataBox?
    }
    private struct DataBox: Decodable {
        let response: ResponseBox?
        enum CodingKeys: String, CodingKey { case response = "Response" }
    }
    private struct ResponseBox: Decodable {
        let data: InnerData?
        enum CodingKeys: String, CodingKey { case data = "Data" }
    }
    private struct InnerData: Decodable {
        let accounts: [Account]?
        enum CodingKeys: String, CodingKey { case accounts = "Accounts" }
    }
    private struct Account: Decodable {
        let cycleCapacityRemain: Double?
        let capacityUsed: Double?
        enum CodingKeys: String, CodingKey {
            case cycleCapacityRemain = "CycleCapacityRemain"
            case capacityUsed = "CapacityUsed"
        }
    }
}
