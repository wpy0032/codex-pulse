import Foundation

struct LimitWindow: Identifiable, Equatable, Sendable {
    let name: String
    let usedPercent: Double
    let windowMinutes: Int
    let resetsAt: Date?

    var id: String { "\(name)-\(windowMinutes)" }

    var remainingPercent: Double {
        max(0, min(100, 100 - usedPercent))
    }

    var normalizedProgress: Double {
        max(0, min(1, usedPercent / 100))
    }
}

struct TokenUsage: Equatable, Sendable {
    let inputTokens: Int
    let cachedInputTokens: Int
    let outputTokens: Int
    let totalTokens: Int
    let contextWindow: Int?

    var contextPercent: Double? {
        guard let contextWindow, contextWindow > 0 else { return nil }
        return min(100, Double(totalTokens) / Double(contextWindow) * 100)
    }
}

struct UsageSnapshot: Equatable, Sendable {
    let recordedAt: Date
    let windows: [LimitWindow]
    let tokens: TokenUsage?
    let statistics: UsageStatistics?
    let planType: String?
    let hasCredits: Bool?
    let creditBalance: String?

    var mostUsedPercent: Double {
        windows.map(\.usedPercent).max() ?? 0
    }
}

struct UsageStatistics: Codable, Equatable, Sendable {
    let totalTokens: Int
    let peakTokens: Int
    let longestTaskDuration: TimeInterval
    let currentStreakDays: Int
    let longestStreakDays: Int
    let dailyTokens: [DailyTokenUsage]
}

struct DailyTokenUsage: Codable, Identifiable, Equatable, Sendable {
    let day: Date
    let tokens: Int

    var id: Date { day }
}

enum UsageReaderError: LocalizedError, Equatable {
    case sessionsFolderMissing
    case noSessionFiles
    case noUsageRecord

    var errorDescription: String? {
        switch self {
        case .sessionsFolderMissing:
            return "找不到 Codex 会话目录，请先运行一次 Codex。"
        case .noSessionFiles:
            return "还没有 Codex 会话记录。"
        case .noUsageRecord:
            return "会话中暂时没有用量信息，请在 Codex 中发送一条消息后刷新。"
        }
    }
}
