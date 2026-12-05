import AppKit
import SwiftUI

/// 頂部選單列彈窗（參考 FanBar 極簡儀表板風格，支援淺色／深色與繁簡切換）
struct MenuBarPopoverView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            heroMetricsSection

            presetPaneSection

            liveStatusOrBannerSection

            Divider()
                .opacity(0.5)

            topResultsSection

            Divider()
                .opacity(0.5)

            footerSection
        }
        .padding(16)
        .frame(width: 376)
    }

    // MARK: - 頂部標題與狀態列

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.primary.opacity(0.14), Color.primary.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                    )
                CFSTLogoSymbolShape()
                    .fill(
                        store.isRunning
                            ? LinearGradient(
                                colors: [Color.accentColor, Color.cfstEmerald],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            )
                            : LinearGradient(
                                colors: [Color(red: 0.05, green: 0.62, blue: 0.34), Color.cfstEmerald],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            )
                    )
                    .frame(width: 21, height: 21)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                cfstSpeedWordmark

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)

                    Text(store.t(headerSubtitleText))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button {
                openMainWindow()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
            .help(store.t("開啟主視窗與詳細設定"))
        }
    }

    private var cfstSpeedWordmark: some View {
        CFSTWordmarkShape()
            .fill(
                LinearGradient(
                    colors: [Color.primary, Color.primary.opacity(0.84), Color.cfstEmerald.opacity(0.95)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 78, height: 12.5)
            .padding(.vertical, 2)
    }

    private var statusDotColor: Color {
        if store.isRunning { return .accentColor }
        if case .failed = store.phase { return .red }
        if store.lastEmptyFilterWarning { return .orange }
        return Color.cfstEmerald
    }

    private var headerSubtitleText: String {
        let coreVer = store.coreInfo?.version ?? "v2.3.5"
        if store.isRunning {
            return "\(store.currentStepLabel) · \(formatElapsed(store.elapsedSeconds))"
        }
        if case .failed = store.phase {
            return "測速發生異常 · 核心 \(coreVer)"
        }
        if let best = store.bestNode {
            return "測速正常 · \(best.ip) · 核心 \(coreVer)"
        }
        return "待命中 · 核心 \(coreVer)"
    }

    // MARK: - 雙欄核心指標（FanBar 風格）

    private var heroMetricsSection: some View {
        HStack(spacing: 16) {
            latencyMetricColumn
            downloadMetricColumn
        }
    }

    private var latencyMetricColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(store.t("延遲測速"), systemImage: "timer")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(store.t(latencyStatusBadge))
                    .font(.system(size: 11))
                    .foregroundStyle(latencyBadgeColor)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(latencyHeroNumber)
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(latencyHeroUnit)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            SlimProgressBar(
                fraction: latencyBarFraction,
                tint: store.isRunning && !store.latencyFinished ? .accentColor : Color.cfstEmerald
            )

            HStack {
                Text(store.t(latencyBottomLeft))
                Spacer()
                Text(store.t(latencyBottomRight))
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var downloadMetricColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(store.t("下載測速"), systemImage: "arrow.down.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(store.t(downloadStatusBadge))
                    .font(.system(size: 11))
                    .foregroundStyle(downloadBadgeColor)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(downloadHeroNumber)
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(store.t(downloadHeroUnit))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            SlimProgressBar(
                fraction: downloadBarFraction,
                tint: store.isRunning && store.latencyFinished ? .accentColor : Color.cfstEmerald
            )

            HStack {
                Text(store.t(downloadBottomLeft))
                Spacer()
                Text(store.t(downloadBottomRight))
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 延遲欄指標計算

    private var latencyStatusBadge: String {
        if store.isRunning {
            if store.latencyFinished { return "已完成" }
            if case .preparing = store.phase { return "準備中" }
            return "測速中"
        }
        if store.bestNode != nil { return "最優值" }
        return "待命"
    }

    private var latencyBadgeColor: Color {
        if store.isRunning && !store.latencyFinished { return .accentColor }
        if store.latencyFinished || store.bestNode != nil { return Color.cfstEmerald }
        return .secondary
    }

    private var latencyHeroNumber: String {
        if store.isRunning && !store.latencyFinished {
            if store.latencyTotal > 0 {
                let pct = Int((store.latencyProgressFraction * 100).rounded())
                return "\(pct)"
            }
            return "…"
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
        if store.isRunning {
            return store.latencyProgressFraction
        }
        if let best = store.bestNode {
            return max(0.15, min(1.0, 1.0 - (best.latencyMs / 350.0)))
        }
        return 0.0
    }

    private var latencyBottomLeft: String {
        if store.isRunning || store.latencyTotal > 0 {
            if store.latencyTotal > 0 {
                return "\(store.latencyCompleted)/\(store.latencyTotal)"
            }
            return "掃描中"
        }
        return "TCP / HTTP"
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

    // MARK: 下載欄指標計算

    private var downloadStatusBadge: String {
        if store.isRunning {
            if store.currentPresetDisableDownload { return "已略過" }
            if store.downloadFinished { return "已完成" }
            if store.latencyFinished { return "測速中" }
            return "排隊中"
        }
        if store.bestNode != nil { return "最優值" }
        return "待命"
    }

    private var downloadBadgeColor: Color {
        if store.isRunning && store.latencyFinished && !store.currentPresetDisableDownload {
            return .accentColor
        }
        if store.downloadFinished || store.bestNode != nil { return Color.cfstEmerald }
        return .secondary
    }

    private var downloadHeroNumber: String {
        if store.isRunning {
            if store.currentPresetDisableDownload { return "--" }
            if store.latencyFinished {
                let total = max(store.downloadTotal, 1)
                return "\(store.downloadCompleted)/\(total)"
            }
            return "0/\(max(store.downloadTotal, 1))"
        }
        if let best = store.bestNode {
            return best.downloadSpeedMBps > 0 ? String(format: "%.2f", best.downloadSpeedMBps) : "--"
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
        if store.isRunning {
            return store.downloadProgressFraction
        }
        if let best = store.bestNode, best.downloadSpeedMBps > 0 {
            return max(0.15, min(1.0, best.downloadSpeedMBps / 50.0))
        }
        return 0.0
    }

    private var downloadBottomLeft: String {
        if store.isRunning {
            return "耗時 \(formatElapsed(store.elapsedSeconds))"
        }
        if !store.latestResults.isEmpty {
            return "有效 \(store.latestResults.count) 筆"
        }
        return "實測頻寬"
    }

    private var downloadBottomRight: String {
        if let preset = store.selectedPreset {
            if preset.disableDownload {
                return "僅測延遲"
            }
            if let minSpeed = preset.minSpeedMBps, minSpeed > 0 {
                return String(format: "≥ %.0f MB/s", minSpeed)
            }
            return "前 \(preset.downloadCount) 節點"
        }
        return "階段 2/2"
    }

    // MARK: - 預設窗格（FanBar Segmented Tray）

    private var presetPaneSection: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: min(3, max(1, store.presets.count)))

        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(store.presets) { preset in
                presetPaneButton(preset)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
        )
    }

    private func presetPaneButton(_ preset: TestPreset) -> some View {
        let isRunningThis = store.isRunning && store.activePresetID == preset.id
        let isSelected = store.selectedPresetID == preset.id
        let isHighlighted = isRunningThis || (!store.isRunning && isSelected)

        return Button {
            store.startTest(preset: preset)
        } label: {
            HStack(spacing: 5) {
                if isRunningThis {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: preset.iconName)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(store.t(preset.name))
                    .font(.system(size: 12, weight: isHighlighted ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isHighlighted ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHighlighted ? Color.primary.opacity(0.14) : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(isRunningThis ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(store.isRunning)
        .help(preset.subtitle.isEmpty ? store.t(preset.name) : store.t("\(preset.name)：\(preset.subtitle)"))
    }

    // MARK: - 即時狀態列 / 警示橫幅

    @ViewBuilder
    private var liveStatusOrBannerSection: some View {
        if store.isRunning {
            HStack(spacing: 8) {
                Text(store.t("\(store.activePresetName) · \(store.phase.statusText)"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer()

                Button(role: .destructive) {
                    store.cancelTest()
                } label: {
                    Label(store.t("停止"), systemImage: "stop.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.mini)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.1))
            )
        } else if case .failed(let message) = store.phase {
            statusBanner(text: store.t(message), systemImage: "exclamationmark.triangle.fill", tint: .red)
        } else if store.lastEmptyFilterWarning {
            statusBanner(
                text: store.t("沒有達到速度／延遲門檻的有效節點，建議調整預設條件。"),
                systemImage: "info.circle.fill",
                tint: .orange
            )
        } else if store.phase == .cancelled {
            statusBanner(text: store.t("已手動停止本次測速。"), systemImage: "stop.circle.fill", tint: .secondary)
        } else {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.cfstEmerald)
                Text(store.t("點擊預設即可快速開始"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func statusBanner(text: String, systemImage: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .font(.caption)
                .padding(.top, 1)

            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.1))
        )
    }

    // MARK: - Top 3 最優節點

    private var topResultsSection: some View {
        let maxSpeed = max(store.topThreeNodes.map(\.downloadSpeedMBps).max() ?? 1.0, 1.0)

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(store.t("最優節點（Top 3）"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Spacer()

                if !store.topThreeNodes.isEmpty {
                    let isCopiedBest = store.copiedIndicatorID == "menubar-copy-best"
                    Button {
                        store.copyTopNodes(count: 1, feedbackID: "menubar-copy-best")
                    } label: {
                        Text(store.t(isCopiedBest ? "已經在剪貼板" : "複製最優"))
                            .font(.system(size: 11, weight: isCopiedBest ? .medium : .regular))
                            .foregroundStyle(isCopiedBest ? Color.cfstEmerald : Color.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.topThreeNodes.isEmpty {
                Text(store.t("尚無有效測速節點，點選上方預設窗格即可開始"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(store.topThreeNodes.enumerated()), id: \.element.id) { index, node in
                        topNodeCard(rank: index + 1, node: node, maxSpeed: maxSpeed)
                    }
                }
            }
        }
    }

    private func topNodeCard(rank: Int, node: SpeedTestNode, maxSpeed: Double) -> some View {
        let feedbackID = "top-\(node.id.uuidString)"
        let isCopied = store.copiedIndicatorID == feedbackID
        let speedFraction = node.downloadSpeedMBps > 0
            ? max(0.12, min(1.0, node.downloadSpeedMBps / maxSpeed))
            : 0.0

        return Button {
            store.copyIP(node.ip, feedbackID: feedbackID)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text("#\(rank)")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(rank == 1 ? Color.cfstEmerald : .secondary)
                        .frame(width: 22, alignment: .leading)

                    Text(node.ip)
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary)

                    if !node.regionCode.isEmpty {
                        Text(node.regionCode)
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.primary.opacity(0.09)))
                    }

                    Spacer()

                    if node.downloadSpeedMBps > 0 {
                        Text(node.formattedSpeed)
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.cfstEmerald)
                    } else {
                        Text(node.formattedLatency)
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.cfstEmerald)
                    }

                    Image(systemName: isCopied ? "checkmark.circle.fill" : "doc.on.doc")
                        .font(.system(size: 11))
                        .foregroundStyle(isCopied ? Color.cfstEmerald : .secondary)
                }

                if speedFraction > 0 {
                    SlimProgressBar(fraction: speedFraction, tint: Color.cfstEmerald, height: 3)
                }

                HStack(spacing: 10) {
                    Text(store.t("延遲 \(node.formattedLatency)"))
                    Text(store.t("丟包 \(node.formattedLossRate)"))
                    Spacer()
                    Text(store.t(isCopied ? "已複製到剪貼簿" : "點擊複製 IP"))
                        .foregroundStyle(isCopied ? Color.cfstEmerald : Color.secondary.opacity(0.75))
                }
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isCopied ? Color.cfstEmerald.opacity(0.5) : Color.primary.opacity(0.06), lineWidth: 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(store.t("點擊複製 IP 位址"))
    }

    // MARK: - 底部工具列（FanBar 風格）

    private var footerSection: some View {
        HStack {
            Button(store.t("開啟主視窗")) {
                openMainWindow()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)

            Spacer()

            if let lastRun = store.lastRunDate {
                Text(lastRun, style: .time)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            Button {
                NSApp.terminate(nil)
            } label: {
                HStack(spacing: 4) {
                    Text(store.t("退出"))
                    Text("⌘Q")
                        .foregroundStyle(.tertiary)
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func formatElapsed(_ seconds: TimeInterval) -> String {
        String(format: "%.1fs", seconds)
    }
}

/// 左右寬、上下扁的銳利幾何 CFST 藝術字向量路徑
struct CFSTWordmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 78.6
        let sy = rect.height / 14.0

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let shearedX = x - 0.18 * y + 2.52
            return CGPoint(x: rect.minX + shearedX * sx, y: rect.minY + y * sy)
        }

        func addPolygon(_ points: [(CGFloat, CGFloat)], to path: inout Path) {
            guard let first = points.first else { return }
            path.move(to: pt(first.0, first.1))
            for p in points.dropFirst() {
                path.addLine(to: pt(p.0, p.1))
            }
            path.closeSubpath()
        }

        var path = Path()

        // C
        addPolygon([
            (2.5, 0), (16, 0), (16, 2.7), (3.8, 2.7),
            (3.8, 11.3), (16, 11.3), (16, 14), (2.5, 14),
            (0, 11.5), (0, 2.5)
        ], to: &path)

        // F
        addPolygon([
            (20, 0), (35, 0), (35, 2.7), (23.4, 2.7),
            (23.4, 5.7), (33.2, 5.7), (31.8, 8.3), (23.4, 8.3),
            (23.4, 14), (20, 14)
        ], to: &path)

        // S
        addPolygon([
            (41.2, 0), (55, 0), (55, 2.7), (42.4, 2.7),
            (42.4, 5.7), (52.8, 5.7), (55, 7.8), (55, 11.8),
            (52.8, 14), (39, 14), (39, 11.3), (51.6, 11.3),
            (51.6, 8.2), (41.2, 8.2), (39, 6.1), (39, 2.2)
        ], to: &path)

        // T
        addPolygon([
            (59, 0), (76, 0), (76, 2.7), (69.2, 2.7),
            (69.2, 14), (65.8, 14), (65.8, 2.7), (59, 2.7)
        ], to: &path)

        return path
    }
}

/// FanBar 風格細長圓角進度條
struct SlimProgressBar: View {
    let fraction: Double
    var tint: Color = Color.cfstEmerald
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            let clamped = max(0.0, min(1.0, fraction))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                if clamped > 0 {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(height, geo.size.width * clamped))
                }
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.2), value: fraction)
    }
}
