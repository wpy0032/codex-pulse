import AppKit
import SwiftUI

struct UsageView: View {
    @ObservedObject var store: UsageStore
    @AppStorage("selectedTheme") private var selectedThemeID = UsageTheme.ocean.rawValue
    @AppStorage("usageStatisticsMode") private var statisticsModeID = UsageStatisticsMode.daily.rawValue

    private var theme: UsageTheme {
        UsageTheme(rawValue: selectedThemeID) ?? .ocean
    }

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                header
                glassDivider

                Group {
                    if let snapshot = store.snapshot {
                        ScrollView {
                            VStack(spacing: 12) {
                                hero(snapshot: snapshot)

                                if let statistics = snapshot.statistics {
                                    StatisticsCard(
                                        statistics: statistics,
                                        theme: theme,
                                        selectedModeID: $statisticsModeID
                                    )
                                }

                                ForEach(snapshot.windows) { window in
                                    LimitCard(window: window, theme: theme)
                                }
                            }
                            .padding(12)
                        }
                        .scrollIndicators(.hidden)
                    } else if let error = store.errorMessage {
                        ContentUnavailableView(
                            "暂无用量数据",
                            systemImage: "gauge.with.dots.needle.0percent",
                            description: Text(error)
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(20)
                    } else {
                        ProgressView("正在读取 Codex Pulse…")
                            .controlSize(.small)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }

                glassDivider
                footer
            }
        }
        .frame(
            minWidth: 430,
            idealWidth: 430,
            maxWidth: .infinity,
            minHeight: 430,
            idealHeight: 430,
            maxHeight: .infinity
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.spring(response: 0.34, dampingFraction: 0.88), value: selectedThemeID)
    }

    private var background: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)

            LinearGradient(
                colors: theme.backdrop,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            AngularGradient(
                colors: theme.aura,
                center: .center,
                startAngle: .degrees(28),
                endAngle: .degrees(388)
            )
            .opacity(0.34)
            .blur(radius: 26)
            .scaleEffect(1.25)

            LinearGradient(
                colors: [
                    .white.opacity(0.24),
                    .clear,
                    .black.opacity(0.10)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }

    private var glassDivider: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [.clear, .white.opacity(0.26), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(height: 1)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(theme.iconGradient)
                    .shadow(color: theme.primary.opacity(0.34), radius: 12, y: 6)

                Image(systemName: "command")
                    .font(.system(size: 17, weight: .black))
                    .foregroundStyle(.white)
            }
            .frame(width: 34, height: 34)
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(.white.opacity(0.36), lineWidth: 1)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Codex Pulse")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                if store.isRefreshing {
                    Text("正在同步…")
                        .font(.caption)
                        .foregroundStyle(theme.primary)
                } else if let date = store.lastSyncedAt {
                    Text("同步于 \(date.formatted(.relative(presentation: .named)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("仅使用本机数据")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {
                store.refresh(forceStatistics: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                    .rotationEffect(store.isRefreshing ? .degrees(360) : .zero)
                    .animation(
                        store.isRefreshing
                            ? .linear(duration: 0.8).repeatForever(autoreverses: false)
                            : .default,
                        value: store.isRefreshing
                    )
                    .frame(width: 30, height: 30)
                    .glassButton()
            }
            .buttonStyle(.plain)
            .disabled(store.isRefreshing)
            .help("刷新")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func hero(snapshot: UsageSnapshot) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RingProgress(
                    value: snapshot.mostUsedPercent / 100,
                    theme: theme
                )
                Text("\(snapshot.mostUsedPercent.formatted(.number.precision(.fractionLength(0))))")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(theme.primary)
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 6) {
                Text("总览")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(snapshot.mostUsedPercent >= 90 ? "额度很紧张" : "运行状态稳定")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(heroSubtitle(snapshot: snapshot))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .glassCard(accent: theme.primary, cornerRadius: 16)
    }

    private func heroSubtitle(snapshot: UsageSnapshot) -> String {
        guard let reset = snapshot.windows.compactMap(\.resetsAt).min() else {
            return "显示本机 Codex 最近一次用量记录"
        }
        return "\(reset.formatted(.relative(presentation: .numeric)))后有额度重置"
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let error = store.launchAtLoginError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                ForEach(UsageTheme.allCases) { option in
                    Button {
                        selectedThemeID = option.rawValue
                    } label: {
                        ThemeSwatch(theme: option, isSelected: option == theme)
                    }
                    .buttonStyle(.plain)
                    .help(option.title)
                }

                Spacer()

                Toggle("开机启动", isOn: Binding(
                    get: { store.isLaunchAtLoginEnabled },
                    set: { store.setLaunchAtLogin($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(theme.primary)

                Menu {
                    Button("打开数据目录") {
                        store.openSessionsFolder()
                    }
                    Divider()
                    Button("彻底退出 Codex Pulse") {
                        NotificationCenter.default.post(name: .codexAmountFullQuit, object: nil)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 30, height: 26)
                        .glassButton()
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial)
    }
}

private struct LimitCard: View {
    let window: LimitWindow
    let theme: UsageTheme

    private var tint: Color {
        switch window.usedPercent {
        case 90...: return .red
        case 65...: return .orange
        default: return theme.primary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center) {
                Label(window.name, systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(window.usedPercent.formatted(.number.precision(.fractionLength(0))))%")
                    .font(.title3.monospacedDigit().weight(.heavy))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.15), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.20)))
            }

            GlassProgressBar(value: window.normalizedProgress, tint: tint, theme: theme)

            HStack(spacing: 6) {
                Label(
                    "剩余 \(window.remainingPercent.formatted(.number.precision(.fractionLength(0))))%",
                    systemImage: "battery.75percent"
                )
                Spacer()
                if let reset = window.resetsAt {
                    Label(
                        "\(reset.formatted(.relative(presentation: .numeric)))重置",
                        systemImage: "arrow.counterclockwise"
                    )
                    .help("重置时间：\(reset.formatted(date: .abbreviated, time: .shortened))")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(12)
        .glassCard(accent: tint, cornerRadius: 16)
    }
}

private struct StatisticsCard: View {
    let statistics: UsageStatistics
    let theme: UsageTheme
    @Binding var selectedModeID: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Label("Token 统计", systemImage: "chart.xyaxis.line")
                    .font(.subheadline.weight(.semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.primary)

                Spacer()

                Picker("", selection: $selectedModeID) {
                    ForEach(UsageStatisticsMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 138)
                .controlSize(.small)
            }

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(Array(metrics.prefix(3).enumerated()), id: \.offset) { _, metric in
                        statItem(value: metric.value, title: metric.title)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(Array(metrics.suffix(2).enumerated()), id: \.offset) { _, metric in
                        statItem(value: metric.value, title: metric.title)
                    }
                }
            }
            .padding(8)
            .background(.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(0.10))
            }

            TokenHeatmap(
                statistics: statistics,
                mode: UsageStatisticsMode(rawValue: selectedModeID) ?? .daily,
                theme: theme
            )
        }
        .padding(12)
        .glassCard(accent: theme.secondary, cornerRadius: 16)
    }

    private var metrics: [(value: String, title: String)] {
        [
            (formattedTokenCount(statistics.totalTokens), "累计 Token 数"),
            (formattedTokenCount(statistics.peakTokens), "峰值 Token 数"),
            (formattedDuration(statistics.longestTaskDuration), "最长任务时长"),
            ("\(statistics.currentStreakDays) 天", "当前连续天数"),
            ("\(statistics.longestStreakDays) 天", "最长连续天数")
        ]
    }

    private func statItem(value: String, title: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.58)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, minHeight: 42)
        .multilineTextAlignment(.center)
        .padding(.vertical, 5)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.08))
        }
    }

    private func formattedTokenCount(_ value: Int) -> String {
        if value >= 100_000_000 {
            return "\((Double(value) / 100_000_000).formattedDecimal(maxDigits: 1))亿"
        }
        if value >= 10_000 {
            return "\((Double(value) / 10_000).formattedDecimal(maxDigits: 1))万"
        }
        return value.formatted(.number)
    }

    private func formattedDuration(_ duration: TimeInterval) -> String {
        let minutes = max(0, Int(duration / 60))
        if minutes >= 1_440 {
            return "\(minutes / 1_440) 天"
        }
        if minutes >= 60 {
            return "\(minutes / 60) 小时 \(minutes % 60) 分"
        }
        return "\(max(1, minutes)) 分"
    }
}

private struct TokenHeatmap: View {
    let statistics: UsageStatistics
    let mode: UsageStatisticsMode
    let theme: UsageTheme

    private let calendar = Calendar.current
    private let daysToShow = 371
    private let cellSize: CGFloat = 3.8
    private let cellSpacing: CGFloat = 1.6

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Token 活动")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text(mode.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                heatmap
                monthLabels
            }
        }
        .padding(10)
        .background(.black.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.10))
        }
    }

    private var heatmap: some View {
        HStack(alignment: .top, spacing: cellSpacing) {
            ForEach(weeks, id: \.self) { week in
                VStack(spacing: cellSpacing) {
                    ForEach(week, id: \.self) { day in
                        RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                            .fill(color(for: value(for: day), maxValue: maxValue))
                            .frame(width: cellSize, height: cellSize)
                            .help(helpText(for: day))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var monthLabels: some View {
        HStack(spacing: 0) {
            ForEach(monthMarkers, id: \.date) { marker in
                Text(marker.title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(width: marker.width, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var days: [Date] {
        let today = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -(daysToShow - 1), to: today) else {
            return []
        }
        return (0..<daysToShow).compactMap {
            calendar.date(byAdding: .day, value: $0, to: start)
        }
    }

    private var weeks: [[Date]] {
        stride(from: 0, to: days.count, by: 7).map { index in
            Array(days[index..<min(index + 7, days.count)])
        }
    }

    private var dailyValues: [Date: Int] {
        Dictionary(uniqueKeysWithValues: statistics.dailyTokens.map { ($0.day, $0.tokens) })
    }

    private var weeklyValues: [Date: Int] {
        Dictionary(grouping: statistics.dailyTokens) {
            calendar.dateInterval(of: .weekOfYear, for: $0.day)?.start ?? $0.day
        }
        .mapValues { $0.map(\.tokens).reduce(0, +) }
    }

    private var cumulativeValues: [Date: Int] {
        var total = 0
        var values: [Date: Int] = [:]
        for day in days {
            total += dailyValues[day, default: 0]
            if total > 0 {
                values[day] = total
            }
        }
        return values
    }

    private var maxValue: Int {
        switch mode {
        case .daily:
            return max(1, dailyValues.values.max() ?? 1)
        case .weekly:
            return max(1, weeklyValues.values.max() ?? 1)
        case .cumulative:
            return max(1, cumulativeValues.values.max() ?? 1)
        }
    }

    private var monthMarkers: [(date: Date, title: String, width: CGFloat)] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月"

        let months = stride(from: 0, to: weeks.count, by: 5).compactMap { weekIndex -> (Date, String, CGFloat)? in
            guard let day = weeks[weekIndex].first else { return nil }
            let width = (cellSize + cellSpacing) * 5
            return (day, formatter.string(from: day), width)
        }
        return months
    }

    private func value(for day: Date) -> Int {
        switch mode {
        case .daily:
            return dailyValues[day, default: 0]
        case .weekly:
            let week = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
            return weeklyValues[week, default: 0]
        case .cumulative:
            return cumulativeValues[day, default: 0]
        }
    }

    private func color(for value: Int, maxValue: Int) -> Color {
        guard value > 0 else {
            return Color.primary.opacity(0.075)
        }

        let level = min(1, max(0.12, Double(value) / Double(maxValue)))
        return theme.primary.opacity(0.20 + level * 0.72)
    }

    private func helpText(for day: Date) -> String {
        let value = value(for: day)
        return "\(day.formatted(date: .abbreviated, time: .omitted))：\(value.formatted(.number)) tokens"
    }
}

private struct RingProgress: View {
    let value: Double
    let theme: UsageTheme

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.16), lineWidth: 9)

            Circle()
                .trim(from: 0, to: max(0, min(1, value)))
                .stroke(
                    AngularGradient(colors: theme.ring, center: .center),
                    style: StrokeStyle(lineWidth: 9, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: theme.primary.opacity(0.42), radius: 9)

            Circle()
                .fill(.thinMaterial)
                .padding(15)
        }
        .animation(.easeOut(duration: 0.42), value: value)
    }
}

private struct GlassProgressBar: View {
    let value: Double
    let tint: Color
    let theme: UsageTheme

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.13))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.70), theme.secondary, tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width * max(0, min(1, value)))
                    .shadow(color: tint.opacity(0.38), radius: 6)
            }
        }
        .frame(height: 9)
        .animation(.easeOut(duration: 0.35), value: value)
    }
}

private struct ThemeSwatch: View {
    let theme: UsageTheme
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(theme.iconGradient)
                .frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(.white.opacity(0.34)))

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(.white)
            }
        }
        .padding(4)
        .background(isSelected ? .white.opacity(0.18) : .clear, in: Circle())
    }
}

private enum UsageStatisticsMode: String, CaseIterable, Identifiable {
    case daily
    case weekly
    case cumulative

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "每日"
        case .weekly: return "每周"
        case .cumulative: return "累计"
        }
    }

    var subtitle: String {
        switch self {
        case .daily: return "按天显示"
        case .weekly: return "按周汇总"
        case .cumulative: return "累计增长"
        }
    }
}

private enum UsageTheme: String, CaseIterable, Identifiable {
    case ocean
    case graphite
    case sunset
    case neon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ocean: return "海蓝"
        case .graphite: return "石墨"
        case .sunset: return "日落"
        case .neon: return "霓虹"
        }
    }

    var primary: Color {
        switch self {
        case .ocean: return .cyan
        case .graphite: return .mint
        case .sunset: return .orange
        case .neon: return .pink
        }
    }

    var secondary: Color {
        switch self {
        case .ocean: return .indigo
        case .graphite: return .blue
        case .sunset: return .pink
        case .neon: return .purple
        }
    }

    var tertiary: Color {
        switch self {
        case .ocean: return .blue
        case .graphite: return .gray
        case .sunset: return .yellow
        case .neon: return .cyan
        }
    }

    var backdrop: [Color] {
        switch self {
        case .ocean:
            return [.cyan.opacity(0.24), .blue.opacity(0.10), .indigo.opacity(0.22)]
        case .graphite:
            return [.gray.opacity(0.24), .mint.opacity(0.12), .black.opacity(0.12)]
        case .sunset:
            return [.orange.opacity(0.25), .pink.opacity(0.17), .purple.opacity(0.14)]
        case .neon:
            return [.pink.opacity(0.22), .purple.opacity(0.18), .cyan.opacity(0.14)]
        }
    }

    var aura: [Color] {
        switch self {
        case .ocean:
            return [.cyan, .blue, .indigo, .cyan]
        case .graphite:
            return [.mint, .gray, .blue, .mint]
        case .sunset:
            return [.yellow, .orange, .pink, .purple, .yellow]
        case .neon:
            return [.pink, .purple, .cyan, .blue, .pink]
        }
    }

    var ring: [Color] {
        [primary, secondary, tertiary, primary]
    }

    var iconGradient: LinearGradient {
        LinearGradient(
            colors: [primary, secondary, tertiary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private extension Double {
    func formattedDecimal(maxDigits: Int) -> String {
        formatted(.number.precision(.fractionLength(0...maxDigits)))
    }
}

private extension View {
    func glassButton() -> some View {
        background(.thinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.24)))
            .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
    }

    func glassCard(accent: Color, cornerRadius: CGFloat) -> some View {
        background(.thinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(0.34),
                                accent.opacity(0.20),
                                .white.opacity(0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .shadow(color: accent.opacity(0.10), radius: 18, y: 8)
            .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
    }
}
