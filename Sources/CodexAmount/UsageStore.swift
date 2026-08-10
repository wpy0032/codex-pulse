import AppKit
import Combine
import Foundation
import ServiceManagement
import UserNotifications

/// 配色偏好。
enum AppearancePref: String, CaseIterable, Sendable {
    case system
    case light
    case dark
}

/// 菜单栏常驻显示内容。
enum MenubarMode: Equatable, Hashable {
    case worst
    case agent(AgentID)

    var storageValue: String {
        switch self {
        case .worst: return "worst"
        case .agent(let id): return "agent:\(id.rawValue)"
        }
    }

    init(storageValue: String) {
        if storageValue.hasPrefix("agent:"),
           let id = AgentID(rawValue: String(storageValue.dropFirst(6))) {
            self = .agent(id)
        } else {
            self = .worst
        }
    }
}

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var agents: [AgentUsage] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastSyncedAt: Date?
    @Published var launchAtLoginError: String?
    @Published var menubarMode: MenubarMode {
        didSet { UserDefaults.standard.set(menubarMode.storageValue, forKey: Self.menubarKey) }
    }
    @Published var refreshInterval: TimeInterval {
        didSet {
            UserDefaults.standard.set(refreshInterval, forKey: Self.intervalKey)
            restartTimer()
        }
    }
    @Published var alertsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(alertsEnabled, forKey: Self.alertsKey)
            if alertsEnabled { requestNotificationAuthorization() }
        }
    }
    @Published var appearancePref: AppearancePref {
        didSet {
            UserDefaults.standard.set(appearancePref.rawValue, forKey: Self.appearanceKey)
            applyAppearance()
        }
    }

    private let readers: [any AgentUsageReader]
    private var timer: AnyCancellable?
    /// 每个来源独立刷新。联网来源变慢时，本地 Codex/Qoder 仍能按时更新。
    private var activeReaderIDs: Set<AgentID> = []
    /// 刷新期间再次收到刷新请求时，完成后立刻补读一次，避免漏掉刚写入的数据。
    private var pendingReaderIDs: Set<AgentID> = []
    /// 已就“超阈值”发过通知的 agent，回落到阈值以下时清除，避免重复打扰。
    private var alertedAgents: Set<AgentID> = []
    private let alertThreshold = 90.0

    private static let menubarKey = "agentpulse.menubarMode"
    private static let intervalKey = "agentpulse.refreshInterval"
    private static let alertsKey = "agentpulse.alertsEnabled"
    private static let appearanceKey = "agentpulse.appearance"

    init(readers: [any AgentUsageReader] = [
        CodexAgentReader(),
        QoderUsageReader(),
        WorkBuddyUsageReader()
    ]) {
        self.readers = readers
        let stored = UserDefaults.standard.string(forKey: Self.menubarKey) ?? "worst"
        self.menubarMode = MenubarMode(storageValue: stored)
        let interval = UserDefaults.standard.double(forKey: Self.intervalKey)
        self.refreshInterval = interval > 0 ? interval : 30
        // 告警通知默认开启（首次运行未写入时视为 true）。
        self.alertsEnabled = UserDefaults.standard.object(forKey: Self.alertsKey) as? Bool ?? true
        self.appearancePref = AppearancePref(rawValue: UserDefaults.standard.string(forKey: Self.appearanceKey) ?? "") ?? .system
        applyAppearance()
        if alertsEnabled { requestNotificationAuthorization() }
        refresh()
        restartTimer()
    }

    // MARK: - 菜单栏展示

    /// 参与“最紧张额度”比较的 agent（含百分比额度）。
    var worst: (agent: AgentUsage, percent: Double)? {
        agents.compactMap { agent -> (AgentUsage, Double)? in
            guard let percent = agent.worstPercent else { return nil }
            return (agent, percent)
        }
        .max(by: { $0.1 < $1.1 })
    }

    var menubarPercent: Double? {
        switch menubarMode {
        case .worst:
            return worst?.percent
        case .agent(let id):
            return agents.first(where: { $0.id == id })?.worstPercent
        }
    }

    var menubarTitle: String {
        switch menubarMode {
        case .worst:
            if let worst { return "\(Self.pct(worst.percent))%" }
        case .agent(let id):
            if let agent = agents.first(where: { $0.id == id }) {
                if let percent = agent.worstPercent { return "\(Self.pct(percent))%" }
                if let credits = agent.headlineQuota?.creditsText { return credits }
            }
        }
        return agents.isEmpty ? (errorMessage == nil ? "…" : "—") : "•"
    }

    /// 可在菜单栏“仅显示某 Agent”里选择的项（仅已检测到的）。
    var menubarAgentChoices: [AgentUsage] { agents }

    var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    // MARK: - 刷新

    func refresh() {
        for reader in readers {
            if activeReaderIDs.contains(reader.id) {
                pendingReaderIDs.insert(reader.id)
            } else {
                startRefresh(reader)
            }
        }
    }

    private func startRefresh(_ reader: any AgentUsageReader) {
        activeReaderIDs.insert(reader.id)
        isRefreshing = true

        Task {
            let usage = await reader.read()
            apply(usage, for: reader.id)
            activeReaderIDs.remove(reader.id)
            lastSyncedAt = Date()
            isRefreshing = !activeReaderIDs.isEmpty

            if pendingReaderIDs.remove(reader.id) != nil {
                startRefresh(reader)
            }
        }
    }

    private func apply(_ usage: AgentUsage?, for id: AgentID) {
        var byID = Dictionary(uniqueKeysWithValues: agents.map { ($0.id, $0) })
        byID[id] = usage

        let order = Dictionary(uniqueKeysWithValues: readers.enumerated().map { ($0.element.id, $0.offset) })
        agents = byID.values.sorted {
            (order[$0.id] ?? .max) < (order[$1.id] ?? .max)
        }
        errorMessage = agents.isEmpty ? "未检测到任何受支持的 Agent。" : nil
        evaluateAlerts(for: agents)
    }

    // MARK: - 额度告警通知

    private func evaluateAlerts(for agents: [AgentUsage]) {
        guard alertsEnabled else { return }
        for agent in agents {
            guard agent.isAuthoritative else { continue }
            guard let percent = agent.worstPercent else { continue }
            if percent >= alertThreshold {
                if !alertedAgents.contains(agent.id) {
                    alertedAgents.insert(agent.id)
                    postAlert(agent: agent, percent: percent)
                }
            } else {
                alertedAgents.remove(agent.id)
            }
        }
    }

    private func requestNotificationAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func applyAppearance() {
        switch appearancePref {
        case .system: NSApplication.shared.appearance = nil
        case .light: NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case .dark: NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func postAlert(agent: AgentUsage, percent: Double) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "额度告警 · \(agent.name)"
        let detail = agent.headlineQuota.map { "（\($0.name)）" } ?? ""
        content.body = "已用 \(Self.pct(percent))%\(detail)，注意节流。"
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "agentpulse.alert.\(agent.id.rawValue)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func restartTimer() {
        timer = Timer.publish(every: refreshInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refresh() }
    }

    private static func pct(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    // MARK: - 设置项

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
            objectWillChange.send()
        } catch {
            launchAtLoginError = "设置开机启动失败：\(error.localizedDescription)"
        }
    }

    func openSource(for agent: AgentUsage) {
        let url: URL?
        switch agent.id {
        case .codex:
            url = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".codex/sessions", isDirectory: true)
        case .qoder:
            url = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Qoder", isDirectory: true)
        case .workbuddy:
            url = URL(string: "https://www.codebuddy.cn/profile/plan")
        }
        if let url { NSWorkspace.shared.open(url) }
    }
}
