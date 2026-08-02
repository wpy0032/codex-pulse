import Foundation

/// 将既有的 `CodexUsageReader`（读取 ~/.codex/sessions JSONL）适配为统一的 AgentUsageReader。
struct CodexAgentReader: AgentUsageReader {
    let id: AgentID = .codex

    private let reader: CodexUsageReader

    init(reader: CodexUsageReader = CodexUsageReader()) {
        self.reader = reader
    }

    func read() async -> AgentUsage? {
        let snapshot: UsageSnapshot
        do {
            snapshot = try reader.latestUsage(loadStatistics: false)
        } catch UsageReaderError.sessionsFolderMissing {
            return nil // 本机没有 Codex → 不展示
        } catch {
            // 目录存在但暂无用量记录：仍视为已检测到。
            return AgentUsage(
                id: id,
                quotas: [],
                subtitle: "已安装 · 暂无用量记录",
                source: "~/.codex/sessions",
                note: (error as? LocalizedError)?.errorDescription
            )
        }

        let quotas = snapshot.windows.map { window in
            AgentQuota(
                name: "最近额度快照 · \(window.name)",
                usedPercent: nil,
                detail: "本地会话记录显示已用 \(Self.percentText(window.usedPercent))% · \(Self.resetText(window.resetsAt))",
                creditsText: nil
            )
        }

        guard !quotas.isEmpty else {
            return AgentUsage(
                id: id,
                plan: Self.planName(snapshot.planType),
                planAutoDetected: snapshot.planType != nil,
                quotas: [],
                subtitle: "已安装 · 暂无额度信息",
                source: "~/.codex/sessions"
            )
        }

        let tokenText = snapshot.tokens.map {
            "Token 用量 · 本次会话 \(Self.tokenShort($0.totalTokens))"
        } ?? "Token 用量统计"

        return AgentUsage(
            id: id,
            plan: Self.planName(snapshot.planType),
            planAutoDetected: snapshot.planType != nil,
            quotas: quotas,
            subtitle: tokenText,
            source: "~/.codex/sessions（Token 统计 + 额度快照）",
            note: "Codex 官方没有公开稳定的本地额度接口；这里的额度百分比来自最近一次会话快照，仅供参考，不参与菜单栏告警。"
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
            return (Double(tokens) / 100_000_000).formatted(.number.precision(.fractionLength(1))) + " 亿"
        case 10_000...:
            return (Double(tokens) / 10_000).formatted(.number.precision(.fractionLength(0))) + " 万"
        default:
            return tokens.formatted(.number)
        }
    }
}
