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
                name: window.name,
                usedPercent: window.usedPercent,
                detail: Self.resetText(window.resetsAt)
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
            "本次会话 \(Self.tokenShort($0.totalTokens)) tokens"
        } ?? "读取自会话日志"

        return AgentUsage(
            id: id,
            plan: Self.planName(snapshot.planType),
            planAutoDetected: snapshot.planType != nil,
            quotas: quotas,
            subtitle: tokenText,
            source: "~/.codex/sessions（本地）"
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
