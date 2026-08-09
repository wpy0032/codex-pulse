import Foundation

struct CodexUsageReader: @unchecked Sendable {
    private let sessionsURL: URL
    private let fileManager: FileManager
    private let maxFilesToInspect = 80
    private let maxStatsFilesToInspect = 240
    private let tailBytes = 8 * 1_024 * 1_024

    init(
        sessionsURL: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/sessions", isDirectory: true),
        fileManager: FileManager = .default
    ) {
        self.sessionsURL = sessionsURL
        self.fileManager = fileManager
    }

    func latestUsage(
        reusingStatistics: UsageStatistics? = nil,
        loadStatistics: Bool = true
    ) throws -> UsageSnapshot {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: sessionsURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw UsageReaderError.sessionsFolderMissing
        }

        let files = try sessionFiles()
        guard !files.isEmpty else {
            throw UsageReaderError.noSessionFiles
        }

        let statistics = reusingStatistics
            ?? (loadStatistics ? usageStatistics(from: Array(files.prefix(maxStatsFilesToInspect))) : nil)
        var newest: UsageSnapshot?
        for url in files.prefix(maxFilesToInspect) {
            guard let snapshot = try latestUsage(in: url, statistics: statistics) else { continue }
            if newest == nil || snapshot.recordedAt > newest!.recordedAt {
                newest = snapshot
            }

            // Files are sorted by modification date. Once we found a record and
            // reached an older day, scanning more files cannot improve freshness.
            if let newest,
               let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               modified < newest.recordedAt.addingTimeInterval(-86_400) {
                break
            }
        }

        guard let newest else {
            throw UsageReaderError.noUsageRecord
        }
        return newest
    }

    private func sessionFiles() throws -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        guard let enumerator = fileManager.enumerator(
            at: sessionsURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var files: [(url: URL, date: Date)] = []
        for case let url as URL in enumerator {
            guard url.pathExtension == "jsonl" else { continue }
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isRegularFile == true else { continue }
            files.append((url, values?.contentModificationDate ?? .distantPast))
        }
        return files.sorted { $0.date > $1.date }.map(\.url)
    }

    private func latestUsage(in url: URL, statistics: UsageStatistics?) throws -> UsageSnapshot? {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let size = try handle.seekToEnd()
        let offset = size > UInt64(tailBytes) ? size - UInt64(tailBytes) : 0
        try handle.seek(toOffset: offset)
        let data = try handle.readToEnd() ?? Data()
        guard var text = String(data: data, encoding: .utf8) else { return nil }

        // A tail read can begin in the middle of a large JSONL record.
        if offset > 0, let firstNewline = text.firstIndex(of: "\n") {
            text.removeSubrange(...firstNewline)
        }

        var latestTokenRecord: SessionRecord?
        var latestLimitRecord: SessionRecord?

        for line in text.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
            guard line.contains("\"type\":\"token_count\"") else { continue }
            guard let data = line.data(using: .utf8),
                  let record = try? JSONDecoder.codex.decode(SessionRecord.self, from: data),
                  record.type == "event_msg",
                  record.payload.type == "token_count" else {
                continue
            }

            if latestTokenRecord == nil, record.payload.info != nil {
                latestTokenRecord = record
            }
            if latestLimitRecord == nil,
               let limits = record.payload.rateLimits,
               !makeWindows(from: limits).isEmpty {
                latestLimitRecord = record
            }

            if latestTokenRecord != nil, latestLimitRecord != nil { break }
        }

        guard let newestRecord = [latestTokenRecord, latestLimitRecord]
            .compactMap({ $0 })
            .max(by: { $0.timestamp < $1.timestamp }) else {
            return nil
        }

        let info = latestTokenRecord?.payload.info
        let total = info?.totalTokenUsage
        let tokens = total.map {
            TokenUsage(
                inputTokens: $0.inputTokens,
                cachedInputTokens: $0.cachedInputTokens,
                outputTokens: $0.outputTokens,
                totalTokens: $0.totalTokens,
                contextWindow: info?.modelContextWindow
            )
        }
        let rateLimits = latestLimitRecord?.payload.rateLimits

        return UsageSnapshot(
            recordedAt: newestRecord.timestamp,
            windows: rateLimits.map { makeWindows(from: $0) } ?? [],
            tokens: tokens,
            statistics: statistics,
            planType: rateLimits?.planType,
            hasCredits: rateLimits?.credits?.hasCredits,
            creditBalance: rateLimits?.credits?.balance
        )
    }

    private func usageStatistics(from files: [URL]) -> UsageStatistics? {
        let calendar = Calendar.current
        var dailyTotals: [Date: Int] = [:]
        var totalTokens = 0
        var peakTokens = 0
        var longestTaskDuration: TimeInterval = 0

        for url in files {
            guard let records = tokenRecords(in: url), !records.isEmpty else { continue }
            let firstDate = records.first?.timestamp
            let lastDate = records.last?.timestamp
            if let firstDate, let lastDate {
                longestTaskDuration = max(longestTaskDuration, lastDate.timeIntervalSince(firstDate))
            }

            var previousTotal = 0
            for record in records {
                guard let info = record.payload.info else { continue }
                let taskTotal = info.totalTokenUsage.totalTokens
                peakTokens = max(peakTokens, taskTotal)

                let tokens = info.lastTokenUsage?.totalTokens
                    ?? max(0, taskTotal - previousTotal)
                previousTotal = taskTotal

                guard tokens > 0 else { continue }
                totalTokens += tokens
                let day = calendar.startOfDay(for: record.timestamp)
                dailyTotals[day, default: 0] += tokens
            }
        }

        guard totalTokens > 0 || peakTokens > 0 else { return nil }

        let activeDays = Set(dailyTotals.keys)
        let today = calendar.startOfDay(for: Date())
        let currentStreak = streakEnding(at: today, activeDays: activeDays, calendar: calendar)
        let longestStreak = longestStreak(activeDays: activeDays, calendar: calendar)
        let daily = dailyTotals
            .map { DailyTokenUsage(day: $0.key, tokens: $0.value) }
            .sorted { $0.day < $1.day }

        return UsageStatistics(
            totalTokens: totalTokens,
            peakTokens: peakTokens,
            longestTaskDuration: longestTaskDuration,
            currentStreakDays: currentStreak,
            longestStreakDays: longestStreak,
            dailyTokens: daily
        )
    }

    private func tokenRecords(in url: URL) -> [SessionRecord]? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        guard let data = try? handle.readToEnd(), let text = String(data: data, encoding: .utf8) else {
            return nil
        }

        return text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .compactMap { line -> SessionRecord? in
                guard line.contains("\"type\":\"token_count\""),
                      let data = line.data(using: .utf8),
                      let record = try? JSONDecoder.codex.decode(SessionRecord.self, from: data),
                      record.type == "event_msg",
                      record.payload.type == "token_count" else {
                    return nil
                }
                return record
            }
    }

    private func streakEnding(at day: Date, activeDays: Set<Date>, calendar: Calendar) -> Int {
        var cursor = day
        var count = 0

        if !activeDays.contains(cursor),
           let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) {
            cursor = yesterday
        }

        while activeDays.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    private func longestStreak(activeDays: Set<Date>, calendar: Calendar) -> Int {
        let days = activeDays.sorted()
        guard !days.isEmpty else { return 0 }

        var longest = 1
        var current = 1
        for index in days.indices.dropFirst() {
            let previous = days[days.index(before: index)]
            let day = days[index]
            if calendar.date(byAdding: .day, value: 1, to: previous) == day {
                current += 1
            } else {
                current = 1
            }
            longest = max(longest, current)
        }
        return longest
    }

    private func makeWindows(from limits: RateLimits) -> [LimitWindow] {
        var result: [LimitWindow] = []
        if let primary = limits.primary {
            result.append(makeWindow(primary, fallbackName: "主要额度"))
        }
        if let secondary = limits.secondary {
            result.append(makeWindow(secondary, fallbackName: "次要额度"))
        }
        if let individual = limits.individualLimit {
            result.append(makeWindow(individual, fallbackName: "模型额度"))
        }
        return result
    }

    private func makeWindow(_ value: WindowPayload, fallbackName: String) -> LimitWindow {
        LimitWindow(
            name: Self.windowName(minutes: value.windowMinutes, fallback: fallbackName),
            usedPercent: value.usedPercent,
            windowMinutes: value.windowMinutes,
            resetsAt: value.resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        )
    }

    static func windowName(minutes: Int, fallback: String) -> String {
        switch minutes {
        case 0..<360:
            let hours = max(1, Int(ceil(Double(minutes) / 60)))
            return "\(hours) 小时额度"
        case 360..<2_880:
            let days = max(1, Int(ceil(Double(minutes) / 1_440)))
            return "\(days) 天额度"
        case 9_000...:
            return "每周额度"
        default:
            return fallback
        }
    }
}

private struct SessionRecord: Decodable {
    let timestamp: Date
    let type: String
    let payload: EventPayload
}

private struct EventPayload: Decodable {
    let type: String
    let info: TokenInfo?
    let rateLimits: RateLimits?
}

private struct TokenInfo: Decodable {
    let totalTokenUsage: TokenPayload
    let lastTokenUsage: TokenPayload?
    let modelContextWindow: Int?
}

private struct TokenPayload: Decodable {
    let inputTokens: Int
    let cachedInputTokens: Int
    let outputTokens: Int
    let totalTokens: Int
}

private struct RateLimits: Decodable {
    let primary: WindowPayload?
    let secondary: WindowPayload?
    let credits: CreditsPayload?
    let individualLimit: WindowPayload?
    let planType: String?
}

private struct WindowPayload: Decodable {
    let usedPercent: Double
    let windowMinutes: Int
    let resetsAt: Int?
}

private struct CreditsPayload: Decodable {
    let hasCredits: Bool?
    let balance: String?
}

private extension JSONDecoder {
    static var codex: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)

            if let date = Self.codexDateWithFractions.date(from: value)
                ?? Self.codexDate.date(from: value) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid Codex timestamp: \(value)"
            )
        }
        return decoder
    }

    private static let codexDateWithFractions: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let codexDate: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}
