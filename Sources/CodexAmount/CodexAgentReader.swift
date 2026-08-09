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

        let tokenText: String
        if let lifetimeTokens = snapshot.lifetimeTokens {
            let current = localSnapshot?.tokens.map { " · 当前会话 \(Self.tokenShort($0.totalTokens))" } ?? ""
            tokenText = "累计 Token \(Self.tokenShort(lifetimeTokens))\(current)"
        } else if let localTokens = localSnapshot?.tokens {
            tokenText = "Token 用量 · 当前会话 \(Self.tokenShort(localTokens.totalTokens))"
        } else {
            tokenText = "官方 Token 用量"
        }

        return AgentUsage(
            id: .codex,
            plan: Self.planName(snapshot.planType),
            planAutoDetected: snapshot.planType != nil,
            quotas: quotas,
            subtitle: tokenText,
            source: "Codex App Server（官方额度 + 用量）",
            updatedAt: snapshot.fetchedAt,
            note: "额度和累计 Token 来自 Codex 官方 App Server；当前会话 Token 仅作辅助参考。"
        )
    }

    private static func localUsage(_ snapshot: UsageSnapshot) -> AgentUsage {
        let quotas = snapshot.windows.map { window in
            AgentQuota(
                name: "最近额度快照 · \(window.name)",
                usedPercent: nil,
                detail: "本地会话记录显示已用 \(Self.percentText(window.usedPercent))% · \(Self.resetText(window.resetsAt))",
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
            updatedAt: snapshot.recordedAt,
            note: "暂时无法连接 Codex 官方 App Server；当前数据来自本地会话快照，仅供参考，不参与菜单栏告警。"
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
