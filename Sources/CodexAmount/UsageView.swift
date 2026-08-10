import AppKit
import SwiftUI

// MARK: - 颜色与工具

private enum Palette {
    static let accent = Color(red: 0.35, green: 0.62, blue: 1.0)
    static let ok = Color(red: 0.20, green: 0.78, blue: 0.35)      // iOS systemGreen
    static let warn = Color(red: 1.0, green: 0.58, blue: 0.0)      // iOS systemOrange
    static let danger = Color(red: 1.0, green: 0.23, blue: 0.19)   // iOS systemRed

    static func tint(_ percent: Double) -> Color {
        switch percent {
        case 90...: return danger
        case 65...: return warn
        default: return ok
        }
    }
}

private func pct(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0)))
}

private func moodText(_ percent: Double) -> String {
    switch percent {
    case 90...: return "额度告急，注意节流"
    case 65...: return "用量偏高，留意重置"
    default: return "运行状态稳定"
    }
}

/// 环形进度。
private struct RingView: View {
    let percent: Double
    var size: CGFloat = 92
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.004, min(1, percent / 100)))
                .stroke(Palette.tint(percent),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: percent)
        }
        .frame(width: size, height: size)
    }
}

/// 真实应用图标（已安装则用系统图标），Codex 用 SF 符号。
private struct AgentIcon: View {
    let id: AgentID
    var side: CGFloat = 34

    var body: some View {
        Group {
            if let image = Self.appImage(for: id) {
                Image(nsImage: image).resizable()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: side * 0.26, style: .continuous)
                        .fill(Color.black)
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: side * 0.42, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.26, style: .continuous))
    }

    private static func appImage(for id: AgentID) -> NSImage? {
        switch id {
        case .codex:
            // Codex 使用打包内置的 OpenAI logo（黑底白 logo）。
            if let url = Bundle.main.url(forResource: "codex", withExtension: "png") {
                return NSImage(contentsOf: url)
            }
            return nil
        case .qoder:
            return appIcon(atPath: "/Applications/Qoder.app")
        case .workbuddy:
            return appIcon(atPath: "/Applications/WorkBuddy.app")
        }
    }

    private static func appIcon(atPath path: String) -> NSImage? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return NSWorkspace.shared.icon(forFile: path)
    }
}

// MARK: - 主视图

struct UsageView: View {
    @ObservedObject var store: UsageStore

    private enum Route: Equatable {
        case home
        case detail(AgentID)
        case settings
    }
    @State private var route: Route = .home
    @State private var spinning = false

    var body: some View {
        ZStack(alignment: .top) {
            VisualEffectView(material: .hudWindow, blending: .behindWindow)
                .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    switch route {
                    case .home: homePage
                    case .detail(let id): detailPage(id)
                    case .settings: settingsPage
                    }
                }
                .padding(14)
                .frame(width: 350)
            }
        }
        .frame(width: 350, height: 430)
    }

    // MARK: 总览

    private var homePage: some View {
        VStack(spacing: 12) {
            header
            if store.agents.isEmpty {
                emptyState
            } else {
                heroCard
                agentListCard
            }
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white)
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.black)
            }
            .frame(width: 44, height: 44)
            .shadow(color: .black.opacity(0.25), radius: 8, y: 4)

            VStack(alignment: .leading, spacing: 2) {
                Text("Agent Pulse").font(.system(size: 20, weight: .bold))
                Text(syncText).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            iconButton("arrow.clockwise") {
                spinning = true
                store.refresh()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { spinning = false }
            }
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(spinning ? .linear(duration: 0.9) : .default, value: spinning)
            iconButton("gearshape.fill") { withAnimation(.spring(response: 0.35)) { route = .settings } }
        }
    }

    private var heroCard: some View {
        Group {
            if let worst = store.worst {
                let percent = worst.percent
                let quota = worst.agent.headlineQuota
                HStack(spacing: 16) {
                    ZStack {
                        RingView(percent: percent, size: 92, lineWidth: 8)
                        Text("\(pct(percent))%").font(.system(size: 22, weight: .bold))
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("最紧张额度 · \(worst.agent.name.uppercased())")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                        Text(moodText(percent)).font(.system(size: 18, weight: .bold))
                        if let quota {
                            Text("\(quota.name) 已用 \(pct(percent))% · \(quota.detail)")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .glassCard()
            } else if let first = store.agents.first(where: { $0.headlineQuota?.creditsText != nil }) {
                // 无百分比额度时（只有余额型），展示第一个余额
                HStack(spacing: 16) {
                    AgentIcon(id: first.id, side: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(first.name.uppercased())
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                        Text(first.headlineQuota?.creditsText ?? "—")
                            .font(.system(size: 24, weight: .bold))
                        Text(first.headlineQuota?.name ?? "余额")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .glassCard()
            }
        }
    }

    private var agentListCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(store.agents.enumerated()), id: \.element.id) { index, agent in
                Button {
                    withAnimation(.spring(response: 0.35)) { route = .detail(agent.id) }
                } label: {
                    agentRow(agent)
                }
                .buttonStyle(.plain)
                if index < store.agents.count - 1 {
                    Divider().padding(.leading, 60)
                }
            }
        }
        .padding(.vertical, 4)
        .glassCard()
    }

    private func agentRow(_ agent: AgentUsage) -> some View {
        HStack(spacing: 12) {
            AgentIcon(id: agent.id, side: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.name).font(.system(size: 15, weight: .semibold))
                Text(agent.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                    .lineLimit(1)
                if let updatedAt = agent.updatedAt {
                    Text("数据更新于 \(Self.dataTime(updatedAt))")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 8)
            meter(agent)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func meter(_ agent: AgentUsage) -> some View {
        let rated = agent.quotas.filter { $0.usedPercent != nil }
        if !rated.isEmpty {
            HStack(spacing: 6) {
                ForEach(rated) { quota in
                    RingView(percent: quota.usedPercent ?? 0, size: 24, lineWidth: 3.2)
                }
                if let top = rated.map({ $0.usedPercent ?? 0 }).max() {
                    Text("\(pct(top))%").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.tint(top))
                        .frame(width: 42, alignment: .trailing)
                }
            }
        } else if let credits = agent.headlineQuota?.creditsText {
            Text(credits).font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.accent)
        } else if !agent.quotas.isEmpty {
            Text("快照").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
        } else {
            Text("—").foregroundStyle(.secondary)
        }
    }

    // MARK: 详情

    private func detailPage(_ id: AgentID) -> some View {
        let agent = store.agents.first(where: { $0.id == id })
        return VStack(spacing: 12) {
            navBar(title: agent?.name ?? id.displayName)
            if let agent {
                VStack(spacing: 12) {
                    HStack(spacing: 14) {
                        AgentIcon(id: agent.id, side: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(agent.name).font(.system(size: 18, weight: .bold))
                            if let plan = agent.plan {
                                HStack(spacing: 5) {
                                    Text(plan).font(.system(size: 12, weight: .semibold))
                                    if agent.planAutoDetected {
                                        Text("自动识别").font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(agent.isAuthoritative ? "官方实时" : "备用数据")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(agent.isAuthoritative ? Palette.ok : Palette.warn)
                                }
                            } else {
                                Text(agent.isAuthoritative ? "官方实时" : "备用数据")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(agent.isAuthoritative ? Palette.ok : Palette.warn)
                            }
                            Text(agent.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            if let updatedAt = agent.updatedAt {
                                Text("数据更新于 \(Self.dataTime(updatedAt))")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                    }
                    .padding(16).glassCard()

                    ForEach(agent.quotas) { quota in
                        quotaCard(quota)
                    }

                    if let note = agent.note {
                        Label(note, systemImage: "info.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14).glassCard()
                    }

                    Button {
                        store.openSource(for: agent)
                    } label: {
                        HStack {
                            Image(systemName: agent.needsNetwork ? "safari" : "folder")
                            Text(agent.source).font(.system(size: 12)).lineLimit(1)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                        }
                        .foregroundStyle(.secondary)
                        .padding(14).glassCard()
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func quotaCard(_ quota: AgentQuota) -> some View {
        HStack(spacing: 14) {
            if let percent = quota.usedPercent {
                ZStack {
                    RingView(percent: percent, size: 54, lineWidth: 5)
                    Text("\(pct(percent))%").font(.system(size: 13, weight: .bold))
                }
            } else {
                VStack(spacing: 2) {
                    Text(quota.creditsText ?? "参考").font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Palette.accent)
                }
                .frame(width: 54)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(quota.name).font(.system(size: 15, weight: .semibold))
                Text(quota.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16).glassCard()
    }

    // MARK: 设置

    private var settingsPage: some View {
        VStack(spacing: 12) {
            navBar(title: "设置")
            VStack(spacing: 0) {
                settingRow(icon: "menubar.rectangle", tint: Palette.accent, title: "菜单栏显示") {
                    Picker("", selection: menubarBinding) {
                        Text("最紧张额度 %").tag(MenubarMode.worst)
                        ForEach(store.menubarAgentChoices) { agent in
                            Text("仅 \(agent.name)").tag(MenubarMode.agent(agent.id))
                        }
                    }
                    .labelsHidden().fixedSize()
                }
                Divider().padding(.leading, 56)
                settingRow(icon: "arrow.clockwise", tint: Palette.ok, title: "自动刷新") {
                    Picker("", selection: intervalBinding) {
                        Text("每 10 秒").tag(TimeInterval(10))
                        Text("每 30 秒").tag(TimeInterval(30))
                        Text("每 60 秒").tag(TimeInterval(60))
                    }
                    .labelsHidden().fixedSize()
                }
                Divider().padding(.leading, 56)
                settingRow(icon: "power", tint: Palette.warn, title: "开机启动") {
                    Toggle("", isOn: launchBinding).labelsHidden()
                }
                Divider().padding(.leading, 56)
                settingRow(icon: "exclamationmark.triangle.fill", tint: Palette.danger, title: "额度告警通知") {
                    Toggle("", isOn: alertsBinding).labelsHidden()
                }
                Divider().padding(.leading, 56)
                settingRow(icon: "paintpalette.fill", tint: Color(red: 0.35, green: 0.34, blue: 0.84), title: "配色") {
                    Picker("", selection: appearanceBinding) {
                        Text("跟随系统").tag(AppearancePref.system)
                        Text("浅色").tag(AppearancePref.light)
                        Text("深色").tag(AppearancePref.dark)
                    }
                    .labelsHidden().fixedSize()
                }
            }
            .padding(.vertical, 4).glassCard()

            Text("任一 Agent 超过 90% 时发系统通知提醒")
                .font(.system(size: 11)).foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)

            dataSourceCard

            if let error = store.launchAtLoginError {
                Text(error).font(.system(size: 11)).foregroundStyle(Palette.danger)
            }

            Button(role: .destructive) {
                NotificationCenter.default.post(name: .codexAmountFullQuit, object: nil)
            } label: {
                Text("退出 Agent Pulse").frame(maxWidth: .infinity)
                    .padding(.vertical, 10).glassCard()
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
            Text("本地统计 · 数据均来自本机真实来源")
                .font(.system(size: 11)).foregroundStyle(.tertiary)
        }
    }

    private var dataSourceCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("数据源与订阅档位")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 6)
            ForEach(Array(store.agents.enumerated()), id: \.element.id) { index, agent in
                HStack(spacing: 12) {
                    AgentIcon(id: agent.id, side: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(agent.name).font(.system(size: 14, weight: .semibold))
                        Text(agent.source).font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if let plan = agent.plan {
                        HStack(spacing: 5) {
                            Circle().fill(Palette.ok).frame(width: 7, height: 7)
                            Text(agent.planAutoDetected ? "\(plan) · 自动识别" : plan)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Palette.ok)
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                if index < store.agents.count - 1 {
                    Divider().padding(.leading, 60)
                }
            }
        }
        .padding(.bottom, 4).glassCard()
    }

    private func settingRow<Trailing: View>(
        icon: String, tint: Color, title: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint)
                Image(systemName: icon).font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 30, height: 30)
            Text(title).font(.system(size: 14, weight: .medium))
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }

    // MARK: 公共组件

    private func navBar(title: String) -> some View {
        ZStack {
            Text(title).font(.system(size: 16, weight: .semibold))
            HStack {
                Button {
                    withAnimation(.spring(response: 0.35)) { route = .home }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                        Text("总览")
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.bottom, 2)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 34)).foregroundStyle(.secondary)
            Text(store.errorMessage ?? "未检测到任何 Agent")
                .font(.system(size: 13)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(28).glassCard()
    }

    private var footer: some View {
        HStack {
            Text("官方用量 + 本地统计")
            Spacer()
            Button("退出") {
                NotificationCenter.default.post(name: .codexAmountFullQuit, object: nil)
            }
            .buttonStyle(.plain).foregroundStyle(Palette.accent)
        }
        .font(.system(size: 11)).foregroundStyle(.tertiary)
        .padding(.top, 2)
    }

    private func iconButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
    }

    // MARK: 绑定

    private var syncText: String {
        guard let date = store.lastSyncedAt else { return "读取中…" }
        return "同步于 " + date.formatted(.relative(presentation: .named))
    }

    private static func dataTime(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .standard)
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private var menubarBinding: Binding<MenubarMode> {
        Binding(get: { store.menubarMode }, set: { store.menubarMode = $0 })
    }
    private var intervalBinding: Binding<TimeInterval> {
        Binding(get: { store.refreshInterval }, set: { store.refreshInterval = $0 })
    }
    private var launchBinding: Binding<Bool> {
        Binding(get: { store.isLaunchAtLoginEnabled }, set: { store.setLaunchAtLogin($0) })
    }
    private var alertsBinding: Binding<Bool> {
        Binding(get: { store.alertsEnabled }, set: { store.alertsEnabled = $0 })
    }
    private var appearanceBinding: Binding<AppearancePref> {
        Binding(get: { store.appearancePref }, set: { store.appearancePref = $0 })
    }
}

// MARK: - 玻璃卡片修饰

/// 包装 NSVisualEffectView，提供真实的“窗后模糊”玻璃背景（Liquid Glass）。
struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
    }
}

private extension View {
    func glassCard() -> some View {
        self
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}
