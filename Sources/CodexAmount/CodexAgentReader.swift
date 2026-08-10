import Foundation

/// 将既有的 `CodexUsageReader`（读取 ~/.codex/sessions JSONL）适配为统一的 AgentUsageReader。
struct CodexAgentReader: AgentUsageReader {
    let id: AgentID = .codex

    private let reader: CodexUsageReader
    private let officialReader: CodexOfficialUsageReader

    init(
        reader: CodexUsageReader = CodexUsageReader(),
        officialReader: CodexOfficialUsageReader = CodexOfficialUsageReader()
    ) {
        self.reader = reader
        self.officialReader = officialReader
    }

    func read() async -> AgentUsage? {
        async let officialSnapshot = officialReader.read()

        let localSnapshot: UsageSnapshot?
        do {
            localSnapshot = try reader.latestUsage(loadStatistics: false)
        } catch UsageReaderError.sessionsFolderMissing {
            localSnapshot = nil
        } catch {
            localSnapshot = nil
        }

        if let officialSnapshot = await officialSnapshot {
            return Self.officialUsage(officialSnapshot, localSnapshot: localSnapshot)
        }
        guard let localSnapshot else {
            return nil // 本机没有 Codex 或官方服务尚未登录 → 不展示
        }
        return Self.localUsage(localSnapshot)
    }

    private static func officialUsage(
        _ snapshot: CodexOfficialSnapshot,
        localSnapshot: UsageSnapshot?
    ) -> AgentUsage {
        var quotas = snapshot.windows.map { window in
            AgentQuota(
                name: "官方额度 · \(window.name)",
                usedPercent: window.usedPercent,
                detail: "官方已用 \(Self.percentText(window.usedPercent))% · \(window.detail) · \(Self.resetText(window.resetsAt))",
                creditsText: nil
            )
        }
        if snapshot.hasCredits == true {
            quotas.append(
                AgentQuota(
                    name: "官方积分",
                    usedPercent: nil,
                    detail: "Codex 官方积分余额",
                    creditsText: snapshot.creditBalance ?? "—"
                )
            )
        }

        var tokenParts: [String] = []
        if let lifetimeTokens = snapshot.lifetimeTokens {
            tokenParts.append("累计 Token \(Self.tokenShort(lifetimeTokens))")
        }
        if let peakDailyTokens = snapshot.peakDailyTokens {
            tokenParts.append("日峰值 \(Self.tokenShort(peakDailyTokens))")
        }
        if let localTokens = localSnapshot?.tokens {
            tokenParts.append("当前会话 \(Self.tokenShort(localTokens.totalTokens))")
        }
        let tokenText = tokenParts.isEmpty ? "官方 Token 用量" : tokenParts.joined(separator: " · ")
        let source = snapshot.isCached
            ? "Codex App Server（最近成功缓存）"
            : "Codex App Server（官方额度 + 用量）"
        let note = snapshot.isCached
            ? "官方服务暂时没有响应；当前展示最近一次成功同步的官方数据（\(Self.dataTime(snapshot.fetchedAt))），恢复后会自动更新。"
            : "额度和累计 Token 来自 Codex 官方 App Server；当前会话 Token 仅作辅助参考。"

        return AgentUsage(
            id: .codex,
            plan: Self.planName(snapshot.planType),
            planAutoDetected: snapshot.planType != nil,
            quotas: quotas,
            subtitle: tokenText,
            source: source,
            isAuthoritative: !snapshot.isCached,
            updatedAt: snapshot.fetchedAt,
            note: note
        )
    }

    private static func localUsage(_ snapshot: UsageSnapshot) -> AgentUsage {
        let quotas = snapshot.windows.map { window in
            AgentQuota(
                name: "本地额度参考 · \(window.name)",
                usedPercent: window.usedPercent,
                detail: "最近一次 Codex 会话记录已用 \(Self.percentText(window.usedPercent))% · \(Self.resetText(window.resetsAt))",
                creditsText: nil
            )
        }
        let tokenText = snapshot.tokens.map {
            "Token 用量 · 当前会话 \(Self.tokenShort($0.totalTokens))"
        } ?? "Token 用量统计"

        return AgentUsage(
            id: .codex,
            plan: Self.planName(snapshot.planType),
            planAutoDetected: snapshot.planType != nil,
            quotas: quotas,
            subtitle: tokenText,
            source: "~/.codex/sessions（本地备用快照）",
            isAuthoritative: false,
            updatedAt: snapshot.recordedAt,
            note: "官方服务暂时没有响应；当前显示最近一次 Codex 会话记录的额度和 Token，仅供参考，恢复连接后会自动替换为官方数据。"
        )
    }

    private static func planName(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        switch raw.lowercased() {
        case "plus": return "Plus"
        case "pro": return "Pro"
        case "team", "teams": return "Team"
        case "free": return "Free"
        default: return raw.capitalized
        }
    }

    private static func resetText(_ date: Date?) -> String {
        guard let date else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEEE HH:mm 重置"
        return formatter.string(from: date)
    }

    private static func dataTime(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    private static func percentText(_ percent: Double) -> String {
        percent.formatted(.number.precision(.fractionLength(0)))
    }

    private static func tokenShort(_ tokens: Int) -> String {
        switch tokens {
        case 100_000_000...:
            return (Double(tokens) / 100_000_000).formatted(.number.precision(.fractionLength(0...2))) + " 亿"
        case 10_000...:
            return (Double(tokens) / 10_000).formatted(.number.precision(.fractionLength(0...1))) + " 万"
        default:
            return tokens.formatted(.number)
        }
    }
}
