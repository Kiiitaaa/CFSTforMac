import SwiftUI
import UniformTypeIdentifiers

enum MainSidebarTab: String, CaseIterable, Identifiable {
    case results = "測速與結果"
    case presets = "預設管理"
    case history = "歷史紀錄"
    case settings = "核心與設定"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .results: return "speedometer"
        case .presets: return "slider.horizontal.3"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}

/// 主視窗（按需從選單列開啟）：原生 NavigationSplitView 四大分頁
struct MainWindowView: View {
    @Bindable var store: AppStore
    @State private var selectedTab: MainSidebarTab? = .results

    var body: some View {
        NavigationSplitView {
            List(MainSidebarTab.allCases, selection: $selectedTab) { tab in
                Label(store.t(tab.rawValue), systemImage: tab.iconName)
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 175, ideal: 195, max: 230)
        } detail: {
            switch selectedTab ?? .results {
            case .results:
                ResultsDashboardTab(store: store)
            case .presets:
                PresetsEditorView(store: store)
            case .history:
                HistoryTab(store: store)
            case .settings:
                SettingsTab(store: store)
            }
        }
        .navigationTitle(store.t(selectedTab?.rawValue ?? "CFSTforMac"))
    }
}

// MARK: - 1. 測速與結果分頁（FanBar 寬版儀表板風格）

private struct ResultsDashboardTab: View {
    @Bindable var store: AppStore
    @State private var sortOrder: [KeyPathComparator<SpeedTestNode>] = []

    private var displayedResults: [SpeedTestNode] {
        if sortOrder.isEmpty {
            return store.latestResults
        }
        return store.latestResults.sorted(using: sortOrder)
    }

    var body: some View {
        VStack(spacing: 12) {
            heroMetricsRow

            presetControlBar

            if store.isRunning {
                liveProgressStrip
            } else if case .failed(let message) = store.phase {
                statusStrip(store.t(message), systemImage: "exclamationmark.triangle.fill", tint: .red)
            } else if store.lastEmptyFilterWarning {
                statusStrip(
                    store.t("本次測速沒有符合速度或延遲門檻的節點，請嘗試放寬條件或切換其他預設。"),
                    systemImage: "info.circle.fill",
                    tint: .orange
                )
            }

            if displayedResults.isEmpty {
                emptyResultsCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                topThreeHighlightRow

                Table(displayedResults, sortOrder: $sortOrder) {
                    TableColumn(store.t("IP 位址"), value: \.ip) { node in
                        HStack(spacing: 6) {
                            Text(node.ip)
                                .font(.system(.body, design: .monospaced))
                            Spacer()
                            Button {
                                store.copyIP(node.ip, feedbackID: "table-\(node.id)")
                            } label: {
                                Image(systemName: store.copiedIndicatorID == "table-\(node.id)" ? "checkmark.circle.fill" : "doc.on.doc")
                                    .foregroundStyle(store.copiedIndicatorID == "table-\(node.id)" ? Color.cfstEmerald : .secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .width(min: 155, ideal: 195)

                    TableColumn(store.t("下載速度"), value: \.downloadSpeedMBps) { node in
                        Text(node.formattedSpeed)
                            .monospacedDigit()
                            .foregroundStyle(node.downloadSpeedMBps > 0 ? Color.cfstEmerald : .secondary)
                    }
                    .width(min: 95, ideal: 110)

                    TableColumn(store.t("平均延遲"), value: \.latencyMs) { node in
                        Text(node.formattedLatency)
                            .monospacedDigit()
                    }
                    .width(min: 85, ideal: 95)

                    TableColumn(store.t("丟包率"), value: \.lossRate) { node in
                        Text(node.formattedLossRate)
                            .monospacedDigit()
                    }
                    .width(min: 65, ideal: 75)

                    TableColumn(store.t("已發送"), value: \.sent) { node in
                        Text("\(node.sent)")
                            .monospacedDigit()
                    }
                    .width(min: 55, ideal: 65)

                    TableColumn(store.t("已接收"), value: \.received) { node in
                        Text("\(node.received)")
                            .monospacedDigit()
                    }
                    .width(min: 55, ideal: 65)

                    TableColumn(store.t("地區碼"), value: \.regionCode) { node in
                        Text(node.regionCode.isEmpty ? "—" : node.regionCode)
                            .foregroundStyle(node.regionCode.isEmpty ? .tertiary : .primary)
                    }
                    .width(min: 60, ideal: 75)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
            }
        }
        .padding(16)
    }

    // MARK: FanBar 三欄核心指標列

    private var heroMetricsRow: some View {
        HStack(spacing: 12) {
            metricCard(
                icon: "timer",
                title: store.t("延遲測速"),
                badgeText: store.t(latencyBadgeText),
                badgeColor: latencyBadgeColor,
                heroValue: latencyHeroValue,
                heroUnit: latencyHeroUnit,
                fraction: latencyBarFraction,
                barColor: store.isRunning && !store.latencyFinished ? .accentColor : Color.cfstEmerald,
                bottomLeft: store.t(latencyBottomLeft),
                bottomRight: store.t(latencyBottomRight)
            )

            metricCard(
                icon: "arrow.down.circle",
                title: store.t("下載測速"),
                badgeText: store.t(downloadBadgeText),
                badgeColor: downloadBadgeColor,
                heroValue: downloadHeroValue,
                heroUnit: store.t(downloadHeroUnit),
                fraction: downloadBarFraction,
                barColor: store.isRunning && store.latencyFinished ? .accentColor : Color.cfstEmerald,
                bottomLeft: store.t(downloadBottomLeft),
                bottomRight: store.t(downloadBottomRight)
            )

            statusSummaryCard
        }
    }

    private func metricCard(
        icon: String,
        title: String,
        badgeText: String,
        badgeColor: Color,
        heroValue: String,
        heroUnit: String,
        fraction: Double,
        barColor: Color,
        bottomLeft: String,
        bottomRight: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(badgeText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(badgeColor)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(heroValue)
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(heroUnit)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            SlimProgressBar(fraction: fraction, tint: barColor, height: 4.5)

            HStack {
                Text(bottomLeft)
                Spacer()
                Text(bottomRight)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
        )
    }

    private var statusSummaryCard: some View {
        let dotColor: Color = {
            if store.isRunning { return .accentColor }
            if case .failed = store.phase { return .red }
            if store.lastEmptyFilterWarning { return .orange }
            return Color.cfstEmerald
        }()

        let statusText: String = {
            if store.isRunning { return "測速中" }
            if case .failed = store.phase { return "異常" }
            if store.bestNode != nil { return "完成" }
            return "待命"
        }()

        let overallFraction: Double = {
            if !store.isRunning {
                return store.bestNode != nil ? 1.0 : 0.0
            }
            if store.currentPresetDisableDownload {
                return store.latencyProgressFraction
            }
            return store.latencyProgressFraction * 0.5 + store.downloadProgressFraction * 0.5
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(store.t("最優節點與狀態"), systemImage: "bolt.horizontal.circle")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 4) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)
                    Text(store.t(statusText))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(dotColor)
                }
            }

            if store.isRunning {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(String(format: "%.1f", store.elapsedSeconds))
                        .font(.system(size: 27, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(store.t("秒 · \(store.currentStepLabel)"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if let best = store.bestNode {
                let isCopied = store.copiedIndicatorID == "dashboard-hero-best"
                Button {
                    store.copyIP(best.ip, feedbackID: "dashboard-hero-best")
                } label: {
                    HStack(spacing: 6) {
                        Text(best.ip)
                            .font(.system(size: 18, weight: .bold, design: .monospaced))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if !best.regionCode.isEmpty {
                            Text(best.regionCode)
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.primary.opacity(0.09)))
                        }

                        Spacer(minLength: 2)

                        Image(systemName: isCopied ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(.system(size: 12))
                            .foregroundStyle(isCopied ? Color.cfstEmerald : .secondary)
                    }
                    .frame(height: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(store.t("點擊複製最優 IP"))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(store.t("準備就緒"))
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                }
                .frame(height: 32, alignment: .leading)
            }

            SlimProgressBar(fraction: overallFraction, tint: store.isRunning ? .accentColor : Color.cfstEmerald, height: 4.5)

            HStack {
                Text(store.t(store.selectedPreset?.name ?? "未選擇預設"))
                Spacer()
                Text(store.t("核心 \(store.coreInfo?.version ?? "v2.3.5")"))
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
        )
    }

    // 延遲與下載指標計算
    private var latencyBadgeText: String {
        if store.isRunning {
            if store.latencyFinished { return "已完成" }
            if case .preparing = store.phase { return "準備中" }
            return "測速中"
        }
        return store.bestNode != nil ? "最優值" : "待命"
    }

    private var latencyBadgeColor: Color {
        if store.isRunning && !store.latencyFinished { return .accentColor }
        if store.latencyFinished || store.bestNode != nil { return Color.cfstEmerald }
        return .secondary
    }

    private var latencyHeroValue: String {
        if store.isRunning && !store.latencyFinished {
            guard store.latencyTotal > 0 else { return "…" }
            return "\(Int((store.latencyProgressFraction * 100).rounded()))"
        }
        if let best = store.bestNode {
            return String(format: "%.1f", best.latencyMs)
        }
        return "--"
    }

    private var latencyHeroUnit: String {
        if store.isRunning && !store.latencyFinished {
            return store.latencyTotal > 0 ? "%" : ""
        }
        return "ms"
    }

    private var latencyBarFraction: Double {
        if store.isRunning { return store.latencyProgressFraction }
        if let best = store.bestNode {
            return max(0.15, min(1.0, 1.0 - (best.latencyMs / 350.0)))
        }
        return 0.0
    }

    private var latencyBottomLeft: String {
        if (store.isRunning || store.latencyTotal > 0), store.latencyTotal > 0 {
            return "\(store.latencyCompleted)/\(store.latencyTotal)"
        }
        return store.isRunning ? "掃描中" : "TCP / HTTP"
    }

    private var latencyBottomRight: String {
        if let available = store.latencyAvailable, store.isRunning {
            return "可用 \(available)"
        }
        if let best = store.bestNode {
            return "丟包 \(best.formattedLossRate)"
        }
        return "階段 1/2"
    }

    private var downloadBadgeText: String {
        if store.isRunning {
            if store.currentPresetDisableDownload { return "已略過" }
            if store.downloadFinished { return "已完成" }
            if store.latencyFinished { return "測速中" }
            return "排隊中"
        }
        return store.bestNode != nil ? "最優值" : "待命"
    }

    private var downloadBadgeColor: Color {
        if store.isRunning && store.latencyFinished && !store.currentPresetDisableDownload {
            return .accentColor
        }
        if store.downloadFinished || store.bestNode != nil { return Color.cfstEmerald }
        return .secondary
    }

    private var downloadHeroValue: String {
        if store.isRunning {
            if store.currentPresetDisableDownload { return "--" }
            let total = max(store.downloadTotal, 1)
            return store.latencyFinished ? "\(store.downloadCompleted)/\(total)" : "0/\(total)"
        }
        if let best = store.bestNode, best.downloadSpeedMBps > 0 {
            return String(format: "%.2f", best.downloadSpeedMBps)
        }
        return "--"
    }

    private var downloadHeroUnit: String {
        if store.isRunning {
            return store.currentPresetDisableDownload ? "" : "節點"
        }
        return "MB/s"
    }

    private var downloadBarFraction: Double {
        if store.isRunning { return store.downloadProgressFraction }
        if let best = store.bestNode, best.downloadSpeedMBps > 0 {
            return max(0.15, min(1.0, best.downloadSpeedMBps / 50.0))
        }
        return 0.0
    }

    private var downloadBottomLeft: String {
        if store.isRunning {
            return "耗時 \(String(format: "%.1fs", store.elapsedSeconds))"
        }
        if !store.latestResults.isEmpty {
            return "有效 \(store.latestResults.count) 筆"
        }
        return "實測頻寬"
    }

    private var downloadBottomRight: String {
        if let preset = store.selectedPreset {
            if preset.disableDownload { return "僅測延遲" }
            if let minSpeed = preset.minSpeedMBps, minSpeed > 0 {
                return String(format: "≥ %.0f MB/s", minSpeed)
            }
            return "前 \(preset.downloadCount) 節點"
        }
        return "階段 2/2"
    }

    // MARK: 預設窗格列 + 操作按鈕

    private var presetControlBar: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(store.presets) { preset in
                        let isSelected = store.selectedPresetID == preset.id
                        let isRunningThis = store.isRunning && store.activePresetID == preset.id

                        Button {
                            store.selectedPresetID = preset.id
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: preset.iconName)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(store.t(preset.name))
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            }
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isSelected ? Color.primary.opacity(0.14) : Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(isRunningThis ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isRunning)
                        .help(store.t(preset.subtitle))
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )
            )

            if store.isRunning {
                Button(role: .destructive) {
                    store.cancelTest()
                } label: {
                    Label(store.t("停止測速"), systemImage: "stop.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            } else {
                Button {
                    if let preset = store.selectedPreset {
                        store.startTest(preset: preset)
                    }
                } label: {
                    Label(store.t("開始測速"), systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.selectedPreset == nil)
            }

            if !store.latestResults.isEmpty {
                let isCopiedBest = store.copiedIndicatorID == "main-copy-best"
                Button {
                    store.copyTopNodes(count: 1, feedbackID: "main-copy-best")
                } label: {
                    Label(
                        store.t(isCopiedBest ? "已經在剪貼板" : "複製最優"),
                        systemImage: isCopiedBest ? "checkmark" : "bolt.fill"
                    )
                }
                .buttonStyle(.bordered)
                .tint(isCopiedBest ? Color.cfstEmerald : nil)

                let copyCount = min(store.settings.defaultCopyCount, store.latestResults.count)
                if copyCount > 1 {
                    let isCopiedTop = store.copiedIndicatorID == "main-copy-top"
                    Button {
                        store.copyTopNodes(count: copyCount, feedbackID: "main-copy-top")
                    } label: {
                        Label(
                            store.t(isCopiedTop ? "已經在剪貼板" : "複製前 \(copyCount) 個"),
                            systemImage: isCopiedTop ? "checkmark" : "doc.on.doc"
                        )
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    // MARK: 實時步驟條

    private var liveProgressStrip: some View {
        HStack(spacing: 16) {
            Text(store.t(store.currentStepLabel))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            Text("·")
                .foregroundStyle(.tertiary)

            Text(store.t("\(store.activePresetName) · \(store.phase.statusText)"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            HStack(spacing: 14) {
                stageProgressPill(
                    title: store.t("1. 延遲"),
                    detail: store.t(store.latencyTotal > 0 ? "\(store.latencyCompleted)/\(store.latencyTotal)" : "準備中"),
                    fraction: store.latencyProgressFraction,
                    isDone: store.latencyFinished,
                    isActive: !store.latencyFinished
                )

                if !store.currentPresetDisableDownload {
                    stageProgressPill(
                        title: store.t("2. 下載"),
                        detail: store.t(store.downloadTotal > 0 ? "\(store.downloadCompleted)/\(store.downloadTotal)" : "排隊中"),
                        fraction: store.downloadProgressFraction,
                        isDone: store.downloadFinished,
                        isActive: store.latencyFinished && !store.downloadFinished
                    )
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.75)
                )
        )
    }

    private func stageProgressPill(title: String, detail: String, fraction: Double, isDone: Bool, isActive: Bool) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isActive ? Color.primary : Color.secondary)

            SlimProgressBar(
                fraction: fraction,
                tint: isDone ? Color.cfstEmerald : (isActive ? Color.accentColor : Color.secondary.opacity(0.4)),
                height: 4
            )
            .frame(width: 86)

            Text(isDone ? store.t("完成") : detail)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(isDone ? Color.cfstEmerald : .secondary)
        }
    }

    // MARK: Top 3 高亮條與空白占位卡

    private var topThreeHighlightRow: some View {
        let topThree = store.topThreeNodes
        let maxSpeed = max(topThree.map(\.downloadSpeedMBps).max() ?? 1.0, 1.0)

        return HStack(spacing: 10) {
            ForEach(Array(topThree.enumerated()), id: \.element.id) { index, node in
                let feedbackID = "dash-top-\(node.id.uuidString)"
                let isCopied = store.copiedIndicatorID == feedbackID
                let speedFraction = node.downloadSpeedMBps > 0
                    ? max(0.12, min(1.0, node.downloadSpeedMBps / maxSpeed))
                    : 0.0

                Button {
                    store.copyIP(node.ip, feedbackID: feedbackID)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("#\(index + 1)")
                                .font(.system(size: 11, weight: .bold).monospacedDigit())
                                .foregroundStyle(index == 0 ? Color.cfstEmerald : .secondary)

                            Text(node.ip)
                                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                .lineLimit(1)

                            if !node.regionCode.isEmpty {
                                Text(node.regionCode)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                            }

                            Spacer()

                            Image(systemName: isCopied ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(.system(size: 11))
                                .foregroundStyle(isCopied ? Color.cfstEmerald : .secondary)
                        }

                        if speedFraction > 0 {
                            SlimProgressBar(fraction: speedFraction, tint: Color.cfstEmerald, height: 3)
                        }

                        HStack {
                            Text(node.downloadSpeedMBps > 0 ? node.formattedSpeed : node.formattedLatency)
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color.cfstEmerald)
                            Spacer()
                            Text(store.t(isCopied ? "已經在剪貼板" : "\(node.formattedLatency) · 丟包 \(node.formattedLossRate)"))
                                .font(.system(size: 10.5))
                                .foregroundStyle(isCopied ? Color.cfstEmerald : .secondary)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(isCopied ? Color.cfstEmerald.opacity(0.55) : Color.primary.opacity(0.07), lineWidth: 0.75)
                            )
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(store.t("點擊複製 IP"))
            }
        }
    }

    private var emptyResultsCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "network")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text(store.t("尚無有效測速結果"))
                .font(.headline)
            Text(store.t("點選上方預設窗格並按下「開始測速」，完成後將顯示所有通過門檻的節點與明細。"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(32)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
                )
        )
    }

    private func statusStrip(_ text: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.09))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(tint.opacity(0.22), lineWidth: 0.75)
                )
        )
    }
}

// MARK: - 2. 歷史紀錄（可展開下拉查看完整節點）

private struct HistoryTab: View {
    @Bindable var store: AppStore
    @State private var expandedRecordIDs: Set<UUID> = []
    @State private var showClearAlert = false

    var body: some View {
        VStack(spacing: 0) {
            if !store.history.isEmpty {
                HStack {
                    Text(store.t("共 \(store.history.count) 筆測速紀錄（點擊紀錄即可展開節點明細）"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button(role: .destructive) {
                        showClearAlert = true
                    } label: {
                        Label(store.t("清除全部紀錄"), systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider()
            }

            if store.history.isEmpty {
                ContentUnavailableView(
                    store.t("尚無歷史紀錄"),
                    systemImage: "clock",
                    description: Text(store.t("每次完成測速後，系統都會自動保存結果以便日後展開查看與對比。"))
                )
            } else {
                List {
                    ForEach(store.history) { record in
                        historyRecordRow(record)
                    }
                }
                .listStyle(.inset)
            }
        }
        .confirmationDialog(
            store.t("確定要清除全部測速歷史紀錄嗎？"),
            isPresented: $showClearAlert,
            titleVisibility: .visible
        ) {
            Button(store.t("清除全部"), role: .destructive) {
                store.clearAllHistory()
                expandedRecordIDs.removeAll()
            }
            Button(store.t("取消"), role: .cancel) {}
        }
    }

    private func historyRecordRow(_ record: TestHistoryRecord) -> some View {
        let isExpandedBinding = Binding(
            get: { expandedRecordIDs.contains(record.id) },
            set: { expanded in
                if expanded {
                    expandedRecordIDs.insert(record.id)
                } else {
                    expandedRecordIDs.remove(record.id)
                }
            }
        )

        return DisclosureGroup(isExpanded: isExpandedBinding) {
            expandedRecordContent(record)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: record.presetSnapshot.iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(store.t(record.presetName))
                            .font(.headline)

                        Text(store.t("\(record.results.count) 筆節點"))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                            .foregroundStyle(.secondary)
                    }

                    Text("\(record.executedAt.formatted(date: .abbreviated, time: .shortened)) · \(store.t("耗時 \(String(format: "%.1fs", record.durationSeconds)) · \(record.ipListName)"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if let best = record.bestNode {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(best.ip)
                            .font(.system(.subheadline, design: .monospaced))
                            .fontWeight(.medium)
                        HStack(spacing: 6) {
                            Text(best.formattedLatency)
                                .foregroundStyle(.secondary)
                            if best.downloadSpeedMBps > 0 {
                                Text("·")
                                    .foregroundStyle(.tertiary)
                                Text(best.formattedSpeed)
                                    .foregroundStyle(Color.cfstEmerald)
                            }
                        }
                        .font(.caption.monospacedDigit())
                    }
                } else {
                    Text(store.t("無達標節點"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.15)) {
                    isExpandedBinding.wrappedValue.toggle()
                }
            }
        }
    }

    @ViewBuilder
    private func expandedRecordContent(_ record: TestHistoryRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if !record.results.isEmpty {
                    let copyCount = min(store.settings.defaultCopyCount, record.results.count)
                    let batchID = "history-batch-\(record.id.uuidString)"
                    Button {
                        store.copyNodes(record.results, count: copyCount, feedbackID: batchID)
                    } label: {
                        Label(
                            store.t(store.copiedIndicatorID == batchID ? "已經在剪貼板" : "複製前 \(copyCount) 個 IP"),
                            systemImage: store.copiedIndicatorID == batchID ? "checkmark" : "doc.on.doc"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Spacer()

                Button(role: .destructive) {
                    store.deleteHistoryRecord(id: record.id)
                    expandedRecordIDs.remove(record.id)
                } label: {
                    Label(store.t("刪除此紀錄"), systemImage: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }
            .padding(.top, 4)

            if record.results.isEmpty {
                Text(store.t("該次測速沒有任何符合條件的有效節點。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 4) {
                    HStack(spacing: 8) {
                        Text("#")
                            .frame(width: 26, alignment: .leading)
                        Text(store.t("IP 位址"))
                            .frame(minWidth: 140, alignment: .leading)
                        Spacer()
                        Text(store.t("下載速度"))
                            .frame(width: 88, alignment: .trailing)
                        Text(store.t("平均延遲"))
                            .frame(width: 72, alignment: .trailing)
                        Text(store.t("丟包"))
                            .frame(width: 44, alignment: .trailing)
                        Text(store.t("發/收"))
                            .frame(width: 48, alignment: .trailing)
                        Text(store.t("地區"))
                            .frame(width: 42, alignment: .center)
                        Spacer()
                            .frame(width: 28)
                    }
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 8)

                    ForEach(Array(record.results.enumerated()), id: \.element.id) { index, node in
                        let rowFeedbackID = "history-node-\(record.id.uuidString)-\(node.id.uuidString)"
                        let isCopied = store.copiedIndicatorID == rowFeedbackID

                        HStack(spacing: 8) {
                            Text("#\(index + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(index == 0 ? Color.cfstEmerald : .secondary)
                                .frame(width: 26, alignment: .leading)

                            Text(node.ip)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minWidth: 140, alignment: .leading)

                            Spacer()

                            Text(node.downloadSpeedMBps > 0 ? node.formattedSpeed : "—")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(node.downloadSpeedMBps > 0 ? Color.cfstEmerald : .secondary)
                                .frame(width: 88, alignment: .trailing)

                            Text(node.formattedLatency)
                                .font(.caption.monospacedDigit())
                                .frame(width: 72, alignment: .trailing)

                            Text(node.formattedLossRate)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)

                            Text("\(node.sent)/\(node.received)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)

                            Text(node.regionCode.isEmpty ? "—" : node.regionCode)
                                .font(.caption2)
                                .foregroundStyle(node.regionCode.isEmpty ? .tertiary : .secondary)
                                .frame(width: 42, alignment: .center)

                            Button {
                                store.copyIP(node.ip, feedbackID: rowFeedbackID)
                            } label: {
                                Image(systemName: isCopied ? "checkmark.circle.fill" : "doc.on.doc")
                                    .font(.caption)
                                    .foregroundStyle(isCopied ? Color.cfstEmerald : .secondary)
                            }
                            .buttonStyle(.borderless)
                            .frame(width: 28)
                            .help(store.t("複製 IP"))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.035))
                        )
                    }
                }
            }
        }
        .padding(.bottom, 6)
    }
}

// MARK: - 3. 核心與設定分頁（含登入時啟動、介面語言、外觀模式與 IP 清單管理）

private struct SettingsTab: View {
    @Bindable var store: AppStore
    @State private var expandedListIDs: Set<UUID> = []
    @State private var showFileImporter = false
    @State private var importErrorMessage: String?
    @State private var isHoveringRepoLink = false
    @State private var isHoveringAboutDev = false
    @State private var showAboutDevelopment = false

    private let cfstRepoURL = URL(string: "https://github.com/XIU2/CloudflareSpeedTest")!

    var body: some View {
        VStack(spacing: 0) {
            Form {
            Section("CFSTforMac") {
                Toggle(store.t("登入時啟動"), isOn: Binding(
                    get: { store.isLaunchAtLoginEnabled },
                    set: { enabled in
                        store.setLaunchAtLogin(enabled)
                    }
                ))

                if store.launchAtLoginStatus == .requiresApproval {
                    HStack {
                        Text(store.t("需在「系統設定 → 一般 → 登入項目」中核准啟動。"))
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(store.t("開啟系統設定")) {
                            LaunchAtLoginService.openSystemSettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                if let loginError = store.launchAtLoginError {
                    Text(store.t("設定失敗：\(loginError)"))
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Picker(store.t("介面語言"), selection: Binding(
                    get: { store.settings.language },
                    set: { newValue in
                        var updated = store.settings
                        updated.language = newValue
                        store.updateSettings(updated)
                    }
                )) {
                    ForEach(AppLanguage.allCases, id: \.self) { lang in
                        Text(store.t(lang.displayName)).tag(lang)
                    }
                }

                Picker(store.t("外觀模式"), selection: Binding(
                    get: { store.settings.appearance },
                    set: { newValue in
                        var updated = store.settings
                        updated.appearance = newValue
                        store.updateSettings(updated)
                    }
                )) {
                    ForEach(AppAppearance.allCases, id: \.self) { mode in
                        Text(store.t(mode.displayName)).tag(mode)
                    }
                }
            }

            Section(store.t("一般偏好")) {
                Toggle(store.t("測速完成發送系統通知"), isOn: Binding(
                    get: { store.settings.enableNotifications },
                    set: { newValue in
                        var updated = store.settings
                        updated.enableNotifications = newValue
                        store.updateSettings(updated)
                    }
                ))

                Stepper(
                    store.t("一鍵複製前 N 個節點：\(store.settings.defaultCopyCount) 個"),
                    value: Binding(
                        get: { store.settings.defaultCopyCount },
                        set: { newValue in
                            var updated = store.settings
                            updated.defaultCopyCount = newValue
                            store.updateSettings(updated)
                        }
                    ),
                    in: 1...10
                )
            }

            Section(store.t("CloudflareST 核心狀態")) {
                if let core = store.coreInfo {
                    LabeledContent(store.t("核心版本"), value: core.version)
                    LabeledContent(store.t("目前來源"), value: store.t(core.source.displayName))
                    LabeledContent(store.t("執行路徑")) {
                        Text(core.url.path)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                } else if let error = store.coreErrorMessage {
                    Text(store.t(error))
                        .foregroundStyle(.red)
                } else {
                    ProgressView(store.t("偵測核心版本中…"))
                }

                Picker(store.t("核心優先策略"), selection: Binding(
                    get: { store.settings.coreSourcePreference },
                    set: { newValue in
                        var updated = store.settings
                        updated.coreSourcePreference = newValue
                        store.updateSettings(updated)
                    }
                )) {
                    ForEach(CoreSourcePreference.allCases, id: \.self) { pref in
                        Text(store.t(pref.displayName)).tag(pref)
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        Task {
                            await store.checkForCoreUpdate()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if store.isCheckingCoreUpdate {
                                ProgressView()
                                    .controlSize(.mini)
                            }
                            Text(store.t(store.isCheckingCoreUpdate ? "檢查中…" : "檢查核心更新"))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(store.isCheckingCoreUpdate || store.isInstallingCoreUpdate || store.isRunning)

                    if let release = store.latestCoreRelease {
                        if store.hasNewerCoreAvailable {
                            Button {
                                Task {
                                    await store.installCoreUpdate()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    if store.isInstallingCoreUpdate {
                                        ProgressView()
                                            .controlSize(.mini)
                                    }
                                    Text(store.t(store.isInstallingCoreUpdate ? "下載安裝中…" : "下載並安裝 \(release.version)"))
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(store.isInstallingCoreUpdate || store.isRunning)
                        } else {
                            Button {
                                Task {
                                    await store.installCoreUpdate()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    if store.isInstallingCoreUpdate {
                                        ProgressView()
                                            .controlSize(.mini)
                                    }
                                    Text(store.t(store.isInstallingCoreUpdate ? "下載安裝中…" : "重新安裝 \(release.version)"))
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(store.isInstallingCoreUpdate || store.isRunning)
                        }
                    }

                    if store.coreInfo?.source == .updated {
                        Button(store.t("還原保底版")) {
                            Task {
                                await store.revertToBundledCore()
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(store.isInstallingCoreUpdate || store.isRunning)
                    }

                    Spacer()

                    Button(store.t("重新偵測核心")) {
                        Task {
                            await store.refreshCoreInfo()
                        }
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                }

                if let status = store.coreUpdateStatusMessage {
                    Text(store.t(status))
                        .font(.caption)
                        .foregroundStyle(Color.cfstEmerald)
                }

                if let updateError = store.coreUpdateErrorMessage {
                    Text(store.t(updateError))
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                HStack(spacing: 8) {
                    Button {
                        Task {
                            await store.updateOfficialIPListsOnline()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if store.isUpdatingOfficialIPLists {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                            Text(store.t(store.isUpdatingOfficialIPLists ? "更新中…" : "線上更新官方清單"))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(store.isUpdatingOfficialIPLists || store.isRunning)

                    Button {
                        let created = store.addIPList(
                            name: store.t("自訂 IP 清單"),
                            ipVersion: .ipv4,
                            content: "104.16.0.0/13\n"
                        )
                        expandedListIDs.insert(created.id)
                    } label: {
                        Label(store.t("新增自訂清單"), systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        showFileImporter = true
                    } label: {
                        Label(store.t("匯入 .txt"), systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    Button(store.t("恢復封包預設")) {
                        store.resetBuiltInIPLists()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if let ipMsg = store.ipListUpdateMessage {
                    Text(store.t(ipMsg))
                        .font(.caption)
                        .foregroundStyle(Color.cfstEmerald)
                }

                if let ipErr = store.ipListUpdateError {
                    Text(store.t(ipErr))
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if let importErrorMessage {
                    Text(store.t(importErrorMessage))
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                ForEach(store.ipLists) { list in
                    ipListRow(list)
                }
            } header: {
                Text(store.t("IP 清單管理（ip.txt / ipv6.txt）"))
            } footer: {
                Text(store.t("預設管理頁面中的「綁定 IP 清單 (-f)」可指定每組預設所使用的 IP 網段。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            }
            .formStyle(.grouped)

            Divider()
                .opacity(0.4)

            HStack(spacing: 8) {
                Text(store.t("CFSTforMac 免費開源"))

                Text("·")
                    .foregroundStyle(.tertiary)

                Link(destination: cfstRepoURL) {
                    HStack(spacing: 5) {
                        GitHubMarkShape()
                            .frame(width: 13, height: 13)
                        Text(store.t("基於 CFST 建立"))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(isHoveringRepoLink ? Color.primary : Color.secondary)
                }
                .onHover { hovering in
                    isHoveringRepoLink = hovering
                }
                .help("https://github.com/XIU2/CloudflareSpeedTest")

                Text("·")
                    .foregroundStyle(.tertiary)

                Button {
                    showAboutDevelopment = true
                } label: {
                    Text(store.t("關於開發"))
                        .foregroundStyle(isHoveringAboutDev ? Color.primary : Color.secondary)
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    isHoveringAboutDev = hovering
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .sheet(isPresented: $showAboutDevelopment) {
            AboutDevelopmentSheet(store: store)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.plainText],
            allowsMultipleSelection: false
        ) { result in
            handleFileImport(result)
        }
    }

    private func ipListRow(_ list: IPList) -> some View {
        let isExpanded = Binding(
            get: { expandedListIDs.contains(list.id) },
            set: { expanded in
                if expanded {
                    expandedListIDs.insert(list.id)
                } else {
                    expandedListIDs.remove(list.id)
                }
            }
        )

        return DisclosureGroup(isExpanded: isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                if !list.isBuiltIn {
                    HStack(spacing: 10) {
                        TextField(store.t("清單名稱"), text: Binding(
                            get: { list.name },
                            set: { newName in
                                var updated = list
                                updated.name = newName
                                store.updateIPList(updated)
                            }
                        ))

                        Picker(store.t("類型"), selection: Binding(
                            get: { list.ipVersion },
                            set: { newVer in
                                var updated = list
                                updated.ipVersion = newVer
                                store.updateIPList(updated)
                            }
                        )) {
                            ForEach(IPVersion.allCases, id: \.self) { ver in
                                Text(ver.displayName).tag(ver)
                            }
                        }
                        .frame(width: 120)
                    }
                }

                TextEditor(text: Binding(
                    get: { list.content },
                    set: { newContent in
                        var updated = list
                        updated.content = newContent
                        store.updateIPList(updated)
                    }
                ))
                .font(.system(size: 11.5, design: .monospaced))
                .frame(height: 120)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(0.04))
                )

                HStack {
                    Text("\(store.t("最後更新："))\(list.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)

                    Spacer()

                    if !list.isBuiltIn {
                        Button(role: .destructive) {
                            expandedListIDs.remove(list.id)
                            store.deleteIPList(id: list.id)
                        } label: {
                            Label(store.t("刪除此清單"), systemImage: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            HStack(spacing: 8) {
                Text(store.t(list.name))
                    .font(.subheadline.weight(.medium))

                Text(list.ipVersion.displayName)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))

                if list.isBuiltIn {
                    Text(store.t("官方"))
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                }

                Spacer()

                Text(store.t("\(list.entryCount) 筆網段"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        importErrorMessage = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                let detectedVersion: IPVersion = text.contains(":") ? .ipv6 : .ipv4
                let baseName = url.deletingPathExtension().lastPathComponent
                let created = store.addIPList(name: baseName, ipVersion: detectedVersion, content: text)
                expandedListIDs.insert(created.id)
            } catch {
                importErrorMessage = "讀取檔案失敗：\(error.localizedDescription)"
            }
        case .failure(let error):
            importErrorMessage = "匯入失敗：\(error.localizedDescription)"
        }
    }
}

/// GitHub Octocat 向量標誌 (24x24 視口等比縮放)
private struct GitHubMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }

        var path = Path()
        path.move(to: p(12, 0.5))
        path.addCurve(to: p(0.5, 12.29), control1: p(5.65, 0.5), control2: p(0.5, 5.78))
        path.addCurve(to: p(8.36, 23.48), control1: p(0.5, 17.5), control2: p(3.8, 21.92))
        path.addCurve(to: p(9.11, 22.86), control1: p(8.94, 23.59), control2: p(9.11, 23.22))
        path.addLine(to: p(9.11, 20.68))
        path.addCurve(to: p(5.32, 19.1), control1: p(5.91, 21.39), control2: p(5.32, 19.1))
        path.addCurve(to: p(3.98, 17.46), control1: p(4.79, 17.74), control2: p(4.04, 17.38))
        path.addCurve(to: p(4.08, 17.13), control1: p(2.94, 16.73), control2: p(4.06, 17.13))
        path.addCurve(to: p(5.84, 18.35), control1: p(5.23, 17.21), control2: p(5.84, 18.35))
        path.addCurve(to: p(9.16, 19.2), control1: p(6.87, 20.15), control2: p(8.54, 19.63))
        path.addCurve(to: p(9.88, 17.64), control1: p(9.26, 18.43), control2: p(9.56, 17.91))
        path.addCurve(to: p(4.65, 11.83), control1: p(7.32, 17.34), control2: p(4.65, 16.33))
        path.addCurve(to: p(5.93, 7.82), control1: p(4.65, 10.55), control2: p(5.1, 9.5))
        path.addCurve(to: p(6.05, 3.86), control1: p(5.8, 7.5), control2: p(5.38, 6.2))
        path.addCurve(to: p(9.21, 5.1), control1: p(6.05, 3.86), control2: p(7.1, 3.52))
        path.addCurve(to: p(14.79, 5.1), control1: p(11.03, 4.58), control2: p(12.97, 4.58))
        path.addCurve(to: p(17.95, 3.86), control1: p(16.9, 3.52), control2: p(17.95, 3.86))
        path.addCurve(to: p(18.07, 7.82), control1: p(18.62, 6.2), control2: p(18.2, 7.5))
        path.addCurve(to: p(19.35, 11.83), control1: p(18.9, 9.5), control2: p(19.35, 10.55))
        path.addCurve(to: p(14.1, 17.63), control1: p(19.35, 16.34), control2: p(16.67, 17.34))
        path.addCurve(to: p(14.89, 19.79), control1: p(14.51, 17.99), control2: p(14.89, 18.72))
        path.addLine(to: p(14.89, 22.86))
        path.addCurve(to: p(15.65, 23.48), control1: p(14.89, 23.22), control2: p(15.07, 23.59))
        path.addCurve(to: p(23.5, 12.29), control1: p(20.2, 21.92), control2: p(23.5, 17.5))
        path.addCurve(to: p(12, 0.5), control1: p(23.5, 5.78), control2: p(18.35, 0.5))
        path.closeSubpath()
        return path
    }
}

/// 關於開發彈窗（居中工整英文排版 + Google Gemini 標誌）
private struct AboutDevelopmentSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private let geminiGradient = LinearGradient(
        colors: [
            Color(red: 0.26, green: 0.52, blue: 0.96),
            Color(red: 0.48, green: 0.42, blue: 0.96),
            Color(red: 0.65, green: 0.45, blue: 0.85),
            Color(red: 0.22, green: 0.74, blue: 0.97)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(geminiGradient.opacity(0.14))
                    .frame(width: 72, height: 72)

                GeminiSparkleShape()
                    .fill(geminiGradient)
                    .frame(width: 38, height: 38)
            }
            .padding(.top, 4)

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("Developed with Google Gemini")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)

                    GeminiSparkleShape()
                        .fill(geminiGradient)
                        .frame(width: 14, height: 14)
                }

                Text("Powered by Gemini 4 Neon")
                    .font(.system(size: 13.5, weight: .medium))
                    .tracking(0.4)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            Divider()
                .frame(width: 180)
                .opacity(0.5)

            Text("CFSTforMac · v0.1.0")
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.tertiary)

            Button(store.t("關閉")) {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 26)
        .frame(width: 380)
    }
}

/// Google Gemini 四角星向量標誌 (24x24 視口等比縮放)
private struct GeminiSparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }

        var path = Path()
        path.move(to: p(12, 0))
        path.addCurve(to: p(24, 12), control1: p(12, 8.2), control2: p(15.8, 12))
        path.addCurve(to: p(12, 24), control1: p(15.8, 12), control2: p(12, 15.8))
        path.addCurve(to: p(0, 12), control1: p(12, 15.8), control2: p(8.2, 12))
        path.addCurve(to: p(12, 0), control1: p(8.2, 12), control2: p(12, 8.2))
        path.closeSubpath()
        return path
    }
}
