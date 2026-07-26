import AppKit
import Combine
import Foundation
import ServiceManagement

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastSyncedAt: Date?
    @Published var launchAtLoginError: String?

    private var timer: AnyCancellable?
    private var lastStatisticsRefreshedAt: Date?
    private let cachedStatistics: UsageStatistics?

    init() {
        cachedStatistics = Self.loadCachedStatistics()
        refresh()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            refresh(forceStatistics: true)
        }
        timer = Timer.publish(every: 30, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.refresh()
            }
    }

    var menuTitle: String {
        guard let snapshot else { return errorMessage == nil ? "Codex …" : "Codex —" }
        return "Codex \(snapshot.mostUsedPercent.formatted(.number.precision(.fractionLength(0))))%"
    }

    var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func refresh(forceStatistics: Bool = false) {
        guard !isRefreshing else { return }
        isRefreshing = true
        let reusableStatistics = reusableStatistics(forceStatistics: forceStatistics)
        let shouldLoadStatistics = forceStatistics

        Task {
            do {
                let value = try await Task.detached(priority: .utility) {
                    try CodexUsageReader().latestUsage(
                        reusingStatistics: reusableStatistics,
                        loadStatistics: shouldLoadStatistics
                    )
                }.value
                snapshot = value
                errorMessage = nil
                if value.statistics != nil, reusableStatistics == nil {
                    lastStatisticsRefreshedAt = Date()
                }
                if shouldLoadStatistics, let statistics = value.statistics {
                    saveCachedStatistics(statistics)
                }
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            lastSyncedAt = Date()
            isRefreshing = false
        }
    }

    private func reusableStatistics(forceStatistics: Bool) -> UsageStatistics? {
        guard !forceStatistics,
              let statistics = snapshot?.statistics ?? cachedStatistics else {
            return nil
        }
        return statistics
    }

    private func saveCachedStatistics(_ statistics: UsageStatistics) {
        let url = Self.statisticsCacheURL()
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(statistics)
            try data.write(to: url, options: .atomic)
        } catch {
            // Cache writes are best-effort; live usage should keep working.
        }
    }

    private static func loadCachedStatistics() -> UsageStatistics? {
        let url = statisticsCacheURL()
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(UsageStatistics.self, from: data)
    }

    private static func statisticsCacheURL() -> URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("Codex Pulse", isDirectory: true)
            .appendingPathComponent("usage-statistics.json")
    }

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

    func openSessionsFolder() {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/sessions", isDirectory: true)
        NSWorkspace.shared.open(url)
    }
}
