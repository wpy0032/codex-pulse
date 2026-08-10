import Foundation

/// 本机可能被检测到的 Agent。仅当读取器返回非 nil 时才在 UI 中展示。
enum AgentID: String, CaseIterable, Sendable {
    case codex
    case qoder
    case workbuddy

    var displayName: String {
        switch self {
        case .codex: return "Codex"
        case .qoder: return "Qoder"
        case .workbuddy: return "WorkBuddy"
        }
    }
}

/// 单个额度窗口/资源项。
/// - `usedPercent` 为 nil 表示这是“余额型”额度（如 WorkBuddy 积分余额），用 `creditsText` 展示。
struct AgentQuota: Identifiable, Sendable, Equatable {
    let name: String
    let usedPercent: Double?
    let detail: String
    let creditsText: String?

    init(name: String, usedPercent: Double?, detail: String, creditsText: String? = nil) {
        self.name = name
        self.usedPercent = usedPercent
        self.detail = detail
        self.creditsText = creditsText
    }

    var id: String { name }

    var isBalanceStyle: Bool { usedPercent == nil }
}

/// 归一化后的单个 Agent 用量快照。
struct AgentUsage: Identifiable, Sendable, Equatable {
    let id: AgentID
    let name: String
    let plan: String?
    let planAutoDetected: Bool
    let quotas: [AgentQuota]
    let subtitle: String
    let source: String
    let needsNetwork: Bool
    /// 是否可以作为菜单栏告警的权威数据。备用快照仍可展示，但不触发告警。
    let isAuthoritative: Bool
    /// 该 Agent 原始数据本身的时间；与应用发起同步的时间区分开。
    let updatedAt: Date?
    /// 非致命的提示（例如联网失败回退、需登录），展示在详情页。
    let note: String?

    init(
        id: AgentID,
        name: String? = nil,
        plan: String? = nil,
        planAutoDetected: Bool = false,
        quotas: [AgentQuota],
        subtitle: String,
        source: String,
        needsNetwork: Bool = false,
        isAuthoritative: Bool = true,
        updatedAt: Date? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.name = name ?? id.displayName
        self.plan = plan
        self.planAutoDetected = planAutoDetected
        self.quotas = quotas
        self.subtitle = subtitle
        self.source = source
        self.needsNetwork = needsNetwork
        self.isAuthoritative = isAuthoritative
        self.updatedAt = updatedAt
        self.note = note
    }

    /// 参与“最紧张额度”比较的百分比（余额型不参与）。
    var worstPercent: Double? {
        quotas.compactMap(\.usedPercent).max()
    }

    /// 列表右侧主展示项：有百分比时取最紧张，否则取第一个余额项。
    var headlineQuota: AgentQuota? {
        quotas.max(by: { ($0.usedPercent ?? -1) < ($1.usedPercent ?? -1) }) ?? quotas.first
    }
}

/// 各 Agent 读取器的统一协议。返回 nil 表示本机未检测到该 Agent（不展示）。
protocol AgentUsageReader: Sendable {
    var id: AgentID { get }
    func read() async -> AgentUsage?
}

enum UsageTint {
    case ok
    case warn
    case danger

    static func forPercent(_ percent: Double) -> UsageTint {
        switch percent {
        case 90...: return .danger
        case 65...: return .warn
        default: return .ok
        }
    }
}
