import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: AppStore

    private var theme: MonitorTheme {
        MonitorTheme(isDark: store.isDarkTheme)
    }

    var body: some View {
        ZStack {
            backgroundLayer

            ScrollView {
                VStack(spacing: 14) {
                    heroCard
                    metricGrid
                    settingsCard
                    detailCard
                }
                .padding(16)
            }
        }
        .frame(minHeight: 600)
        .animation(.easeInOut(duration: 0.22), value: store.isDarkTheme)
    }

    private var backgroundLayer: some View {
        LinearGradient(
            colors: theme.canvasGradient,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(
            RadialGradient(
                colors: [theme.auraPrimary, Color.clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 360
            )
        )
        .overlay(
            RadialGradient(
                colors: [theme.auraSecondary, Color.clear],
                center: .bottomTrailing,
                startRadius: 30,
                endRadius: 280
            )
        )
        .ignoresSafeArea()
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Codex 流量监控")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .textCase(.uppercase)
                        .foregroundStyle(theme.secondaryText)

                    Text(formatCurrency(store.summary?.todaySpentAmount))
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [theme.highlightStart, theme.highlightEnd],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )

                    Text("今日消费")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.secondaryText)
                }

                Spacer(minLength: 12)

                HStack(spacing: 8) {
                    Button {
                        store.toggleTheme()
                    } label: {
                        Label(store.themeButtonTitle, systemImage: store.themeButtonSymbol)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.themeButtonTint)

                    Button(store.showTodayBalanceInMenuBar ? "隐藏余额" : "显示余额") {
                        store.toggleTodayBalanceInMenuBar()
                    }
                    .buttonStyle(.bordered)

                    Button("刷新") {
                        Task { await store.refreshNow() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.refreshButtonTint)
                }
                .controlSize(.small)
            }

            statusRow
        }
        .padding(18)
        .background(cardBackground(accent: true))
    }

    private var statusRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            if store.isFetching {
                Text("刷新中...")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.secondaryText)
            } else if let lastUpdatedAt = store.lastUpdatedAt {
                Text("更新时间 \(lastUpdatedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.secondaryText)
            }

            if let errorMessage = store.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.warningText)
            }
        }
    }

    private var metricGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            MetricCard(title: "本月消费", value: formatCurrency(store.summary?.thisMonthTotalAmount), accent: true, theme: theme)
            MetricCard(title: "每日限额", value: formatCurrency(store.summary?.cardDailyLimit), theme: theme)
            MetricCard(title: "今日 Tokens", value: formatInt(store.summary?.todayTotalTokens), theme: theme)
            MetricCard(title: "今日请求数", value: formatInt(store.summary?.todayRequestCount), theme: theme)
        }
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("设置")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .textCase(.uppercase)
                        .foregroundStyle(theme.secondaryText)
                    Text("浏览器扩展自动回填，也支持手动填写")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.secondaryText)
                }

                HStack(spacing: 8) {
                    actionButton("扩展") { store.openExtensionFolder() }
                    actionButton("浏览器") { store.openDashboardInBrowser() }
                    actionButton("退出") { store.quitApp() }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("授权令牌")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.primaryText)

                TextEditor(text: $store.authorizationDraft)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(height: 84)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(theme.editorBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(theme.editorBorder, lineWidth: 1)
                    )

                Text("先安装一次 Chromium 扩展，再点击“浏览器”去登录。扩展会把 summary 请求头里的 authorization 自动回传到本软件。")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.secondaryText)
                Text(store.captureStatus)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.captureText)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("刷新间隔")
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                    Text("\(Int(store.pollIntervalSeconds))秒")
                        .foregroundStyle(theme.secondaryText)
                }

                Slider(value: $store.pollIntervalSeconds, in: 120 ... 3600, step: 30)
                    .tint(theme.sliderTint)

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("开始时间")
                            .foregroundStyle(theme.secondaryText)
                        DatePicker(
                            "",
                            selection: $store.pollWindowStart,
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("结束时间")
                            .foregroundStyle(theme.secondaryText)
                        DatePicker(
                            "",
                            selection: $store.pollWindowEnd,
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                    }
                }

                Text("只有在时间段内才会自动刷新，也可以手动点击最上面的刷新按钮")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.secondaryText)
            }
            .font(.system(size: 12, weight: .medium, design: .rounded))

            Toggle("鉴权失败时自动打开浏览器", isOn: $store.openLoginOnAuthFailure)
                .toggleStyle(.switch)
                .tint(theme.sliderTint)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(theme.primaryText)

            Text("按钮说明：“扩展”会打开浏览器扩展目录；“浏览器”会用默认 Chromium 浏览器打开 codex-for.me。")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(theme.secondaryText)

            Button("保存设置") {
                Task { await store.saveSettings() }
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.saveButtonTint)
        }
        .padding(18)
        .background(cardBackground())
    }

    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("卡片信息")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .textCase(.uppercase)
                        .foregroundStyle(theme.secondaryText)
                    Text(store.summary?.cardSn ?? "暂无生效卡片")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                DetailField(title: "余额", value: formatCurrency(store.summary?.cardBalance), theme: theme)
                DetailField(title: "卡片", value: store.summary?.cardName ?? "--", theme: theme)
                DetailField(title: "到期时间", value: formatDate(store.summary?.cardExpireDate), theme: theme)
                DetailField(title: "授权来源", value: store.authSourceLabel, theme: theme)
            }
        }
        .padding(18)
        .background(cardBackground(warm: true))
    }

    private func cardBackground(accent: Bool = false, warm: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(theme.cardGradient(accent: accent, warm: warm))
            .shadow(color: theme.cardShadow, radius: 18, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(theme.cardBorder, lineWidth: 1)
            )
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.bordered)
            .controlSize(.small)
            .frame(maxWidth: .infinity)
    }

    private func formatInt(_ value: Int?) -> String {
        guard let value else { return "--" }
        return value.formatted(.number.grouping(.automatic))
    }

    private func formatCurrency(_ value: String?) -> String {
        guard let value else { return "--" }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "--" }
        return trimmed.hasPrefix("$") ? trimmed : "$" + trimmed
    }

    private func formatDate(_ value: String?) -> String {
        guard let value,
              let date = fractionalDateFormatter().date(from: value) ?? ISO8601DateFormatter().date(from: value) else {
            return "--"
        }
        return date.formatted(
            .dateTime
                .locale(Locale(identifier: "zh_CN"))
                .year()
                .month(.wide)
                .day()
                .hour()
                .minute()
        )
    }

    private func fractionalDateFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    var accent = false
    let theme: MonitorTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .textCase(.uppercase)
                .foregroundStyle(theme.secondaryText)
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(
                    accent
                    ? AnyShapeStyle(LinearGradient(colors: [theme.highlightStart, theme.highlightEnd], startPoint: .leading, endPoint: .trailing))
                    : AnyShapeStyle(theme.primaryText)
                )
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(accent ? theme.metricAccentBackground : theme.metricBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(theme.metricBorder, lineWidth: 1)
                )
        )
    }
}

struct DetailField: View {
    let title: String
    let value: String
    let theme: MonitorTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .textCase(.uppercase)
                .foregroundStyle(theme.secondaryText)
            Text(value)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(theme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(theme.detailBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(theme.detailBorder, lineWidth: 1)
                )
        )
    }
}

struct MonitorTheme {
    let isDark: Bool

    var canvasGradient: [Color] {
        isDark
            ? [
                Color(red: 0.03, green: 0.06, blue: 0.10),
                Color(red: 0.05, green: 0.11, blue: 0.16),
                Color(red: 0.08, green: 0.15, blue: 0.21)
            ]
            : [
                Color(red: 0.97, green: 0.98, blue: 1.00),
                Color(red: 0.91, green: 0.95, blue: 0.99)
            ]
    }

    var auraPrimary: Color {
        isDark
            ? Color(red: 0.09, green: 0.67, blue: 0.59).opacity(0.18)
            : Color(red: 0.40, green: 0.83, blue: 0.75).opacity(0.16)
    }

    var auraSecondary: Color {
        isDark
            ? Color(red: 0.15, green: 0.38, blue: 0.86).opacity(0.14)
            : Color(red: 0.35, green: 0.58, blue: 0.96).opacity(0.10)
    }

    var primaryText: Color {
        isDark ? Color(red: 0.92, green: 0.95, blue: 0.98) : Color(red: 0.10, green: 0.16, blue: 0.24)
    }

    var secondaryText: Color {
        isDark ? Color(red: 0.59, green: 0.69, blue: 0.79) : Color(red: 0.32, green: 0.39, blue: 0.48)
    }

    var warningText: Color {
        isDark ? Color(red: 1.00, green: 0.66, blue: 0.34) : .orange
    }

    var captureText: Color {
        isDark ? Color(red: 0.48, green: 0.86, blue: 0.90) : Color(red: 0.04, green: 0.45, blue: 0.58)
    }

    var highlightStart: Color {
        isDark ? Color(red: 0.38, green: 0.95, blue: 0.86) : .mint
    }

    var highlightEnd: Color {
        isDark ? Color(red: 0.37, green: 0.63, blue: 1.00) : .cyan
    }

    var themeButtonTint: Color {
        isDark ? Color(red: 0.36, green: 0.43, blue: 0.98) : Color(red: 0.24, green: 0.31, blue: 0.92)
    }

    var refreshButtonTint: Color {
        isDark ? Color(red: 0.09, green: 0.70, blue: 0.63) : .mint
    }

    var saveButtonTint: Color {
        isDark ? Color(red: 0.23, green: 0.78, blue: 0.93) : .cyan
    }

    var sliderTint: Color {
        isDark ? Color(red: 0.25, green: 0.83, blue: 0.78) : .mint
    }

    var editorBackground: Color {
        isDark ? Color(red: 0.06, green: 0.11, blue: 0.15).opacity(0.96) : Color.white.opacity(0.82)
    }

    var editorBorder: Color {
        isDark ? Color(red: 0.21, green: 0.31, blue: 0.39) : Color(red: 0.77, green: 0.84, blue: 0.93)
    }

    var metricBackground: Color {
        isDark ? Color(red: 0.07, green: 0.12, blue: 0.17).opacity(0.82) : Color.white.opacity(0.78)
    }

    var metricAccentBackground: Color {
        isDark ? Color(red: 0.07, green: 0.19, blue: 0.20).opacity(0.86) : Color(red: 0.90, green: 0.99, blue: 0.96)
    }

    var metricBorder: Color {
        isDark ? Color(red: 0.18, green: 0.29, blue: 0.36) : Color(red: 0.80, green: 0.86, blue: 0.93)
    }

    var detailBackground: Color {
        isDark ? Color(red: 0.07, green: 0.12, blue: 0.17).opacity(0.76) : Color.white.opacity(0.76)
    }

    var detailBorder: Color {
        isDark ? Color(red: 0.20, green: 0.29, blue: 0.37) : Color(red: 0.82, green: 0.87, blue: 0.94)
    }

    var cardBorder: Color {
        isDark ? Color(red: 0.20, green: 0.31, blue: 0.39) : Color(red: 0.79, green: 0.85, blue: 0.93)
    }

    var cardShadow: Color {
        isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.08)
    }

    func cardGradient(accent: Bool = false, warm: Bool = false) -> LinearGradient {
        let colors: [Color]
        if isDark {
            if accent {
                colors = [Color(red: 0.06, green: 0.16, blue: 0.18), Color(red: 0.10, green: 0.22, blue: 0.28)]
            } else if warm {
                colors = [Color(red: 0.18, green: 0.13, blue: 0.09), Color(red: 0.13, green: 0.10, blue: 0.08)]
            } else {
                colors = [Color(red: 0.08, green: 0.13, blue: 0.18), Color(red: 0.10, green: 0.17, blue: 0.24)]
            }
        } else if accent {
            colors = [Color(red: 0.87, green: 0.98, blue: 0.95), Color(red: 0.89, green: 0.95, blue: 1.00)]
        } else if warm {
            colors = [Color(red: 1.00, green: 0.95, blue: 0.87), Color(red: 0.99, green: 0.98, blue: 0.95)]
        } else {
            colors = [Color.white.opacity(0.92), Color(red: 0.94, green: 0.97, blue: 1.00)]
        }

        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
