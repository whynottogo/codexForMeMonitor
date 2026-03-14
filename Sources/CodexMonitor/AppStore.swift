import AppKit
import Combine
import Foundation
import Security

private let appleInterfaceThemeChangedNotification = Notification.Name("AppleInterfaceThemeChangedNotification")
private let pollIntervalRange: ClosedRange<Double> = 120 ... 3600

struct SummaryEnvelope: Decodable {
    let message: String?
    let data: SummaryData?
}

struct SummaryData: Decodable {
    let todayRequestCount: Int?
    let todayTotalTokens: Int?
    let thisMonthTotalAmount: String?
    let sevenDayAvgRequests: String?
    let todaySpentAmount: String?
    let cardName: String?
    let cardSn: String?
    let cardDailyLimit: String?
    let cardBalance: String?
    let cardTotalSpentAmount: String?
    let userRegisteredAt: String?
    let refererCode: String?
    let cardStartDate: String?
    let cardExpireDate: String?

    enum CodingKeys: String, CodingKey {
        case todayRequestCount = "today_request_count"
        case todayTotalTokens = "today_total_tokens"
        case thisMonthTotalAmount = "this_month_total_amount"
        case sevenDayAvgRequests = "seven_day_avg_requests"
        case todaySpentAmount = "today_spent_amount"
        case cardName = "card_name"
        case cardSn = "card_sn"
        case cardDailyLimit = "card_daily_limit"
        case cardBalance = "card_balance"
        case cardTotalSpentAmount = "card_total_spent_amount"
        case userRegisteredAt = "user_registered_at"
        case refererCode = "referer_code"
        case cardStartDate = "card_start_date"
        case cardExpireDate = "card_expire_date"
    }

    var hasRequiredFields: Bool {
        thisMonthTotalAmount != nil && cardDailyLimit != nil && todaySpentAmount != nil
    }
}

struct AppConfig: Codable {
    var pollIntervalSeconds: Double = 300
    var openLoginOnAuthFailure: Bool = true
    var showTodayBalanceInMenuBar: Bool = false
    var pollWindowStartMinutes: Int = 0
    var pollWindowEndMinutes: Int = 1439
}

enum RefreshReason {
    case startup
    case manual
    case poll
}

struct ConfigStore {
    private let fileManager = FileManager.default
    private let directoryName = "CodexMonitor"
    private let fileName = "config.json"

    func load() -> AppConfig {
        do {
            let data = try Data(contentsOf: configURL())
            return try JSONDecoder().decode(AppConfig.self, from: data)
        } catch {
            return AppConfig()
        }
    }

    func save(_ config: AppConfig) {
        do {
            let url = try configURL()
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: nil
            )
            let data = try JSONEncoder.pretty.encode(config)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("Failed to save config: \(error.localizedDescription)")
        }
    }

    private func configURL() throws -> URL {
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return base
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: false)
    }
}

enum KeychainHelper {
    private static let service = "me.codexfor.monitor"
    private static let account = "authorization"

    static func loadAuthorization() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return ""
        }
        return value
    }

    static func saveAuthorization(_ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var insert = query
            insert[kSecValueData as String] = data
            SecItemAdd(insert as CFDictionary, nil)
        }
    }

    static func clearAuthorization() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

@MainActor
final class AppStore: NSObject, ObservableObject {
    @Published var summary: SummaryData?
    @Published var authorizationDraft = ""
    @Published var pollIntervalSeconds: Double = 300
    @Published var openLoginOnAuthFailure = true
    @Published var showTodayBalanceInMenuBar = false
    @Published var isDarkTheme = false
    @Published var pollWindowStart = Date()
    @Published var pollWindowEnd = Date()
    @Published var isFetching = false
    @Published var errorMessage: String?
    @Published var lastUpdatedAt: Date?
    @Published var authSourceLabel = "未设置"
    @Published var captureStatus = "等待捕获 authorization 请求头"

    private let summaryURL = URL(string: "https://codex-for.me/web/api/v1/users/summary")!
    private let dashboardURL = URL(string: "https://codex-for.me/dashboard.html")!
    private let configStore = ConfigStore()
    private var pollTask: Task<Void, Never>?
    private var autoOpenedDashboardForFailure = false
    private var loginHelperWindow: LoginHelperWindowController?
    private var browserCaptureServer: BrowserCaptureServer?
    private var consecutivePollFailureCount = 0
    private let calendar = Calendar(identifier: .gregorian)
    override init() {
        super.init()
        isDarkTheme = systemPrefersDarkTheme()
        applyThemeAppearance()
        observeSystemAppearance()
        Task { await bootstrap() }
    }

    deinit {
        pollTask?.cancel()
        DistributedNotificationCenter.default().removeObserver(self)
    }

    var menuBarBalanceText: String {
        menuBarRemainingBalanceShortText
    }

    var menuBarSymbol: String {
        if summary != nil {
            return "chart.line.uptrend.xyaxis"
        }
        if authorizationDraft.trimmed.isEmpty {
            return "key.horizontal"
        }
        return "waveform.path.ecg"
    }

    var themeButtonTitle: String {
        isDarkTheme ? "深色" : "浅色"
    }

    var themeButtonSymbol: String {
        isDarkTheme ? "moon.stars.fill" : "sun.max.fill"
    }

    func bootstrap() async {
        let config = configStore.load()
        pollIntervalSeconds = config.pollIntervalSeconds.clamped(to: pollIntervalRange)
        openLoginOnAuthFailure = config.openLoginOnAuthFailure
        showTodayBalanceInMenuBar = config.showTodayBalanceInMenuBar
        pollWindowStart = dateForMinutes(config.pollWindowStartMinutes)
        pollWindowEnd = dateForMinutes(config.pollWindowEndMinutes)
        authorizationDraft = KeychainHelper.loadAuthorization()
        authSourceLabel = authorizationDraft.trimmed.isEmpty ? "未设置" : "已保存"
        if authorizationDraft.trimmed.isEmpty {
            captureStatus = "浏览器扩展桥接启动中..."
        } else {
            captureStatus = "正在使用已保存的 authorization"
        }
        startBrowserCaptureServer()
        restartPolling()
        if shouldRunAutomaticPolling(at: Date()) {
            await refresh(reason: .startup)
        } else {
            captureStatus = "当前不在轮询时段内，等待手动刷新或进入轮询时段。"
        }
    }

    func toggleTheme() {
        isDarkTheme.toggle()
        applyThemeAppearance()
    }

    func saveSettings() async {
        let trimmedToken = authorizationDraft.trimmed
        authorizationDraft = trimmedToken

        if trimmedToken.isEmpty {
            KeychainHelper.clearAuthorization()
            authSourceLabel = "已清空"
            captureStatus = "authorization 已清空"
        } else {
            KeychainHelper.saveAuthorization(trimmedToken)
            authSourceLabel = "手动填写"
            captureStatus = "正在使用手动填写的 authorization"
        }

        pollIntervalSeconds = pollIntervalSeconds.clamped(to: pollIntervalRange)
        configStore.save(
            AppConfig(
                pollIntervalSeconds: pollIntervalSeconds,
                openLoginOnAuthFailure: openLoginOnAuthFailure,
                showTodayBalanceInMenuBar: showTodayBalanceInMenuBar,
                pollWindowStartMinutes: minutesSinceMidnight(for: pollWindowStart),
                pollWindowEndMinutes: minutesSinceMidnight(for: pollWindowEnd)
            )
        )
        autoOpenedDashboardForFailure = false
        consecutivePollFailureCount = 0
        restartPolling()
        await refresh(reason: .manual)
    }

    func refreshNow() async {
        autoOpenedDashboardForFailure = false
        await refresh(reason: .manual)
    }

    func toggleTodayBalanceInMenuBar() {
        showTodayBalanceInMenuBar.toggle()
        configStore.save(
            AppConfig(
                pollIntervalSeconds: pollIntervalSeconds,
                openLoginOnAuthFailure: openLoginOnAuthFailure,
                showTodayBalanceInMenuBar: showTodayBalanceInMenuBar,
                pollWindowStartMinutes: minutesSinceMidnight(for: pollWindowStart),
                pollWindowEndMinutes: minutesSinceMidnight(for: pollWindowEnd)
            )
        )
    }

    func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    func openDashboard() {
        if let loginHelperWindow {
            loginHelperWindow.applyTheme(isDarkTheme: isDarkTheme)
            loginHelperWindow.present()
            return
        }

        let helper = LoginHelperWindowController(
            isDarkTheme: isDarkTheme,
            onAuthorizationCaptured: { [weak self] token in
                guard let self else { return }
                let trimmedToken = token.trimmed
                guard !trimmedToken.isEmpty else { return }
                self.authorizationDraft = trimmedToken
                KeychainHelper.saveAuthorization(trimmedToken)
                self.authSourceLabel = "应用内捕获"
                self.captureStatus = "已从请求头捕获 authorization"
                self.autoOpenedDashboardForFailure = false
                Task {
                    await self.refresh(reason: .manual)
                }
            },
            onCaptureStateChanged: { [weak self] state in
                self?.captureStatus = state
            }
        )

        helper.onClose = { [weak self] in
            self?.loginHelperWindow = nil
        }
        loginHelperWindow = helper
        helper.present()
    }

    func openDashboardInBrowser() {
        NSWorkspace.shared.open(dashboardURL)
    }

    func openExtensionFolder() {
        if let extensionURL = Bundle.main.resourceURL?.appendingPathComponent("browser-extension", isDirectory: true),
           FileManager.default.fileExists(atPath: extensionURL.path) {
            NSWorkspace.shared.open(extensionURL)
            return
        }

        let fallbackURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("browser-extension", isDirectory: true)
        NSWorkspace.shared.open(fallbackURL)
    }

    private func startBrowserCaptureServer() {
        guard browserCaptureServer == nil else { return }
        browserCaptureServer = BrowserCaptureServer(
            onAuthorizationCaptured: { [weak self] payload in
                guard let self else { return }
                guard self.matchesCaptureRequest(payload.requestURL, expected: self.summaryURL) else { return }
                let trimmedToken = payload.authorization.trimmed
                guard !trimmedToken.isEmpty else { return }
                self.authorizationDraft = trimmedToken
                KeychainHelper.saveAuthorization(trimmedToken)
                self.authSourceLabel = "浏览器扩展"
                self.captureStatus = "已从浏览器扩展捕获 authorization"
                self.autoOpenedDashboardForFailure = false
                Task {
                    await self.refresh(reason: .manual)
                }
            },
            onStatusChanged: { [weak self] status in
                self?.captureStatus = status
            }
        )
        browserCaptureServer?.start()
    }

    private func matchesCaptureRequest(_ requestURL: String?, expected: URL) -> Bool {
        guard let requestURL,
              let capturedURL = URL(string: requestURL) else {
            return false
        }
        return capturedURL.scheme == expected.scheme
            && capturedURL.host == expected.host
            && capturedURL.path == expected.path
    }

    private func restartPolling() {
        pollTask?.cancel()
        let interval = pollIntervalSeconds.clamped(to: pollIntervalRange)
        pollTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    break
                }
                if self.shouldRunAutomaticPolling(at: Date()) {
                    await self.refresh(reason: .poll)
                }
            }
        }
    }

    private func refresh(reason: RefreshReason) async {
        guard !isFetching else { return }

        let trimmedToken = authorizationDraft.trimmed
        guard !trimmedToken.isEmpty else {
            summary = nil
            errorMessage = "缺少 authorization。请先在浏览器登录后自动回填，或手动粘贴 Bearer token。"
            lastUpdatedAt = nil
            if authSourceLabel != "应用内捕获" {
                captureStatus = "还没有 authorization。请先安装扩展，然后点击“浏览器”登录。"
            }
            maybeOpenDashboardForAuthFailure()
            return
        }

        isFetching = true
        defer { isFetching = false }

        do {
            var request = URLRequest(url: summaryURL)
            request.setValue(trimmedToken, forHTTPHeaderField: "authorization")
            request.timeoutInterval = 20

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                handleInvalidSummary(message: "summary 接口返回了无法识别的响应。", reason: reason)
                return
            }

            let envelope = try JSONDecoder().decode(SummaryEnvelope.self, from: data)
            guard httpResponse.statusCode == 200,
                  let summary = envelope.data,
                  summary.hasRequiredFields else {
                handleInvalidSummary(
                    message: envelope.message ?? "summary 数据缺少必要字段。",
                    reason: reason
                )
                return
            }

            self.summary = summary
            self.errorMessage = nil
            self.lastUpdatedAt = Date()
            self.autoOpenedDashboardForFailure = false
            self.consecutivePollFailureCount = 0
        } catch {
            handleInvalidSummary(message: error.localizedDescription, reason: reason)
        }
    }

    private func handleInvalidSummary(message: String, reason: RefreshReason) {
        summary = nil
        lastUpdatedAt = nil
        errorMessage = message
        if reason != .poll {
            authSourceLabel = authorizationDraft.trimmed.isEmpty ? "未设置" : authSourceLabel
        }
        if reason == .poll {
            consecutivePollFailureCount += 1
            if consecutivePollFailureCount > 5 {
                authorizationDraft = ""
                KeychainHelper.clearAuthorization()
                authSourceLabel = "已清空"
                captureStatus = "轮询连续报错超过 5 次，已自动清空 authorization。"
                consecutivePollFailureCount = 0
            }
        }
        maybeOpenDashboardForAuthFailure()
    }

    private func maybeOpenDashboardForAuthFailure() {
        guard openLoginOnAuthFailure, !autoOpenedDashboardForFailure else { return }
        autoOpenedDashboardForFailure = true
        openDashboardInBrowser()
    }

    private func observeSystemAppearance() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleSystemAppearanceChanged(_:)),
            name: appleInterfaceThemeChangedNotification,
            object: nil
        )
    }

    private func applyThemeAppearance() {
        NSApp.appearance = NSAppearance(named: isDarkTheme ? .darkAqua : .aqua)
        loginHelperWindow?.applyTheme(isDarkTheme: isDarkTheme)
    }

    private func systemPrefersDarkTheme() -> Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    @objc
    private func handleSystemAppearanceChanged(_ notification: Notification) {
        isDarkTheme = systemPrefersDarkTheme()
        applyThemeAppearance()
    }

    private func formatCurrency(_ raw: String?) -> String {
        guard let raw = raw?.trimmed, !raw.isEmpty else { return "--" }
        if raw.hasPrefix("$") {
            return raw
        }
        return "$" + raw
    }

    private var menuBarRemainingBalanceShortText: String {
        guard let remaining = todayRemainingBalance else { return "$--" }
        return "$\(max(Int(remaining.rounded(.down)), 0))"
    }

    private var todayRemainingBalance: Double? {
        guard let limitRaw = summary?.cardDailyLimit?.trimmed,
              let spentRaw = summary?.todaySpentAmount?.trimmed,
              let limit = Double(limitRaw.replacingOccurrences(of: "$", with: "")),
              let spent = Double(spentRaw.replacingOccurrences(of: "$", with: "")) else {
            return nil
        }
        return limit - spent
    }

    private func minutesSinceMidnight(for date: Date) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private func dateForMinutes(_ minutes: Int) -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = max(0, min(23, minutes / 60))
        components.minute = max(0, min(59, minutes % 60))
        components.second = 0
        return calendar.date(from: components) ?? Date()
    }

    private func shouldRunAutomaticPolling(at date: Date) -> Bool {
        let nowMinutes = minutesSinceMidnight(for: date)
        let start = minutesSinceMidnight(for: pollWindowStart)
        let end = minutesSinceMidnight(for: pollWindowEnd)

        if start == end {
            return true
        }
        if start < end {
            return nowMinutes >= start && nowMinutes <= end
        }
        return nowMinutes >= start || nowMinutes <= end
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
