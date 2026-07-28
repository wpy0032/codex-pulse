import Foundation

/// 读取 Qoder 的真实额度。
/// 数据源：~/Library/Application Support/Qoder/User/globalStorage/state.vscdb
/// key `secret://aicoding.auth.creditUsage` 与 `secret://aicoding.auth.userPlan`，
/// 值为 Electron safeStorage(v10) 加密，经钥匙串 "Qoder Safe Storage" 派生密钥解密。
struct QoderUsageReader: AgentUsageReader {
    let id: AgentID = .qoder

    private let dbURL: URL
    private let keychainService: String

    init(
        dbURL: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Qoder/User/globalStorage/state.vscdb"),
        keychainService: String = "Qoder Safe Storage"
    ) {
        self.dbURL = dbURL
        self.keychainService = keychainService
    }

    func read() async -> AgentUsage? {
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return nil }

        // 先解析套餐名（失败不致命）。
        let plan = decodedPlan()

        guard let creditData = try? SQLiteReader.value(
            forKey: "secret://aicoding.auth.creditUsage",
            inItemTableAt: dbURL
        ) ?? nil else {
            // 检测到 Qoder 但读不到额度：仍展示占位提示。
            return AgentUsage(
                id: id,
                plan: plan?.tierName,
                planAutoDetected: plan != nil,
                quotas: [],
                subtitle: "已安装 · 暂无法读取额度",
                source: "Qoder · state.vscdb",
                note: "未找到额度缓存，请在 Qoder 中打开一次「我的用量」。"
            )
        }

        let usage: CreditUsage
        do {
            let plain = try SafeStorage.decryptBufferJSON(creditData, service: keychainService)
            usage = try JSONDecoder().decode(CreditUsage.self, from: plain)
        } catch {
            return AgentUsage(
                id: id,
                plan: plan?.tierName,
                planAutoDetected: plan != nil,
                quotas: [],
                subtitle: "已安装 · 额度解密受阻",
                source: "Qoder · state.vscdb",
                note: (error as? LocalizedError)?.errorDescription
                    ?? "safeStorage 解密失败，可能需要在钥匙串授权 Agent Pulse 访问。"
            )
        }

        var quotas: [AgentQuota] = []
        let resetText = Self.resetText(msSinceEpoch: usage.expiresAt)

        if let plan = usage.userQuota {
            quotas.append(AgentQuota(
                name: "套餐内 Credits",
                usedPercent: (plan.percentage ?? 0) * 100,
                detail: "\(Self.int(plan.used))/\(Self.int(plan.total))\(resetText.map { " · \($0)" } ?? "")"
            ))
        }
        if let pack = usage.orgResourcePackage, pack.available != false {
            quotas.append(AgentQuota(
                name: "资源包",
                usedPercent: (pack.percentage ?? 0) * 100,
                detail: "剩余 \(Self.int(pack.remaining)) / \(Self.int(pack.cap ?? pack.total)) Credits"
            ))
        }

        guard !quotas.isEmpty else { return nil }

        let subtitle: String
        if let plan = usage.userQuota {
            let packText = usage.orgResourcePackage.map { " · 资源包剩 \(Self.int($0.remaining))" } ?? ""
            subtitle = "套餐 \(Self.int(plan.used))/\(Self.int(plan.total))\(packText)"
        } else {
            subtitle = "额度用量"
        }

        return AgentUsage(
            id: id,
            plan: plan?.tierName ?? Self.planName(from: usage.userType),
            planAutoDetected: true,
            quotas: quotas,
            subtitle: subtitle,
            source: "Qoder · state.vscdb（本地解密）"
        )
    }

    private func decodedPlan() -> UserPlan? {
        guard let planData = try? SQLiteReader.value(
            forKey: "secret://aicoding.auth.userPlan",
            inItemTableAt: dbURL
        ) ?? nil,
        let plain = try? SafeStorage.decryptBufferJSON(planData, service: keychainService) else {
            return nil
        }
        return try? JSONDecoder().decode(UserPlan.self, from: plain)
    }

    // MARK: - Helpers

    private static func int(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(0)))
    }

    private static func planName(from userType: String?) -> String? {
        switch userType?.lowercased() {
        case "teams": return "Teams"
        case "pro": return "Pro"
        case "free": return "Free"
        case let other?: return other.capitalized
        default: return nil
        }
    }

    private static func resetText(msSinceEpoch: Double?) -> String? {
        guard let ms = msSinceEpoch, ms > 0 else { return nil }
        let date = Date(timeIntervalSince1970: ms / 1000)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日刷新"
        return formatter.string(from: date)
    }

    // MARK: - Decodables

    private struct CreditUsage: Decodable {
        let userType: String?
        let expiresAt: Double?
        let userQuota: Quota?
        let orgResourcePackage: Quota?
    }

    private struct Quota: Decodable {
        let total: Double?
        let used: Double?
        let remaining: Double?
        let percentage: Double?
        let cap: Double?
        let available: Bool?
    }

    private struct UserPlan: Decodable {
        let planTierName: String?
        var tierName: String? { planTierName }

        enum CodingKeys: String, CodingKey {
            case planTierName = "plan_tier_name"
        }
    }
}
