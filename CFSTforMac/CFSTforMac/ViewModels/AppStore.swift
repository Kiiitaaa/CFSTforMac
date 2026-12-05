import AppKit
import Foundation
import Observation

/// 整個應用的核心狀態中心，驅動選單列與主視窗即時同步
@Observable
@MainActor
final class AppStore {
    // MARK: - 持久化資料
    var presets: [TestPreset] = []
    var ipLists: [IPList] = []
    var history: [TestHistoryRecord] = []
    var settings: AppSettings = AppSettings()

    // MARK: - 核心狀態與線上更新
    var coreInfo: CoreInfo?
    var coreErrorMessage: String?
    var isCheckingCoreUpdate = false
    var isInstallingCoreUpdate = false
    var latestCoreRelease: CoreReleaseInfo?
    var coreUpdateStatusMessage: String?
    var coreUpdateErrorMessage: String?

    // MARK: - IP 清單線上更新狀態
    var isUpdatingOfficialIPLists = false
    var ipListUpdateMessage: String?
    var ipListUpdateError: String?

    // MARK: - 測速執行狀態
    var phase: SpeedTestPhase = .idle
    var activePresetID: UUID?
    var activePresetName: String = ""
    var selectedPresetID: UUID?
    var elapsedSeconds: TimeInterval = 0
    var latestResults: [SpeedTestNode] = []
    var lastRunDate: Date?
    var lastErrorMessage: String?
    var lastEmptyFilterWarning: Bool = false

    // MARK: - 分階段即時進度數據
    var latencyCompleted: Int = 0
    var latencyTotal: Int = 0
    var latencyAvailable: Int?
    var latencyFinished: Bool = false
    var downloadCompleted: Int = 0
    var downloadTotal: Int = 0
    var downloadFinished: Bool = false
    var currentPresetDisableDownload: Bool = false

    // MARK: - 系統整合狀態
    var launchAtLoginStatus: LaunchAtLoginStatus = .disabled
    var launchAtLoginError: String?

    // MARK: - 複製提示狀態
    var copiedIndicatorID: String?

    var isLaunchAtLoginEnabled: Bool {
        launchAtLoginStatus == .enabled
    }

    var resolvedLocale: Locale {
        settings.language.resolvedLocale
    }

    var hasNewerCoreAvailable: Bool {
        guard let latest = latestCoreRelease, let current = coreInfo else { return false }
        return BinaryManager.isVersion(latest.version, newerThan: current.version)
    }

    func t(_ text: String) -> String {
        L10n.t(text, language: settings.language)
    }

    private let runner = CFSTProcessRunner()
    private var timerTask: Task<Void, Never>?
    private var runTask: Task<Void, Never>?
    private var copyFeedbackTask: Task<Void, Never>?

    var isRunning: Bool {
        phase.isRunning
    }

    var topThreeNodes: [SpeedTestNode] {
        Array(latestResults.prefix(3))
    }

    var bestNode: SpeedTestNode? {
        latestResults.first
    }

    var selectedPreset: TestPreset? {
        presets.first { $0.id == selectedPresetID } ?? presets.first
    }

    var currentStepLabel: String {
        if currentPresetDisableDownload {
            switch phase {
            case .preparing:
                return "步驟 1/1 · 初始化"
            case .latencyTesting:
                return "步驟 1/1 · 延遲測速"
            case .parsing:
                return "步驟 1/1 · 整理結果"
            default:
                return "單階段測速"
            }
        } else {
            switch phase {
            case .preparing:
                return "步驟 1/2 · 初始化"
            case .latencyTesting:
                return "步驟 1/2 · 延遲測速"
            case .downloadTesting:
                return "步驟 2/2 · 下載測速"
            case .parsing:
                return "步驟 2/2 · 整理結果"
            default:
                return "雙階段測速"
            }
        }
    }

    var latencyProgressFraction: Double {
        if latencyFinished { return 1.0 }
        guard latencyTotal > 0 else { return 0.0 }
        return min(1.0, max(0.0, Double(latencyCompleted) / Double(latencyTotal)))
    }

    var downloadProgressFraction: Double {
        if currentPresetDisableDownload { return 0.0 }
        if downloadFinished { return 1.0 }
        guard downloadTotal > 0 else { return 0.0 }
        return min(1.0, max(0.0, Double(downloadCompleted) / Double(downloadTotal)))
    }

    var menuBarCompactStatus: String? {
        guard isRunning else { return nil }
        switch phase {
        case .preparing:
            return "…"
        case .latencyTesting(let completed, let total, _):
            guard total > 0 else { return "測延遲" }
            let pct = Int((Double(completed) / Double(total) * 100).rounded())
            return "\(min(100, max(0, pct)))%"
        case .downloadTesting(let completed, let total):
            let effectiveTotal = total > 0 ? total : downloadTotal
            if effectiveTotal > 0 {
                return "\(completed)/\(effectiveTotal)"
            }
            return "測下載"
        case .parsing:
            return "整理"
        default:
            return nil
        }
    }

    init() {
        loadInitialData()
        Task {
            await refreshCoreInfo()
            if settings.enableNotifications {
                NotificationService.shared.requestAuthorizationIfNeeded()
            }
        }
    }

    // MARK: - 初始化與核心檢查

    private func loadInitialData() {
        try? StorageService.shared.ensureDirectoriesExist()

        let loadedLists = StorageService.shared.loadIPLists() ?? []
        if loadedLists.isEmpty {
            ipLists = IPListManager.shared.seedBuiltInLists()
            StorageService.shared.saveIPLists(ipLists)
        } else {
            ipLists = loadedLists
        }

        let loadedPresets = StorageService.shared.loadPresets() ?? []
        if loadedPresets.isEmpty {
            presets = TestPreset.builtInPresets
            StorageService.shared.savePresets(presets)
        } else {
            var migrated = loadedPresets
            var didMigrate = false
            if let quickIndex = migrated.firstIndex(where: { $0.id == TestPreset.quickPresetID }),
               migrated[quickIndex].minSpeedMBps == nil,
               !migrated[quickIndex].disableDownload {
                migrated[quickIndex].minSpeedMBps = 1.0
                migrated[quickIndex].maxLossRate = migrated[quickIndex].maxLossRate ?? 0.25
                migrated[quickIndex].subtitle = "高併發快測 · 過濾無效節點 (≥ 1 MB/s)"
                didMigrate = true
            }
            presets = migrated
            if didMigrate {
                StorageService.shared.savePresets(presets)
            }
        }

        history = StorageService.shared.loadHistory() ?? []
        settings = StorageService.shared.loadSettings() ?? AppSettings()
        selectedPresetID = presets.first?.id
        launchAtLoginStatus = LaunchAtLoginService.currentStatus()
        applyAppearance()
    }

    func applyAppearance() {
        NSApp?.appearance = settings.appearance.nsAppearance
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            launchAtLoginStatus = LaunchAtLoginService.currentStatus()
        } catch {
            launchAtLoginStatus = LaunchAtLoginService.currentStatus()
            launchAtLoginError = error.localizedDescription
        }
    }

    func refreshLaunchAtLoginStatus() {
        launchAtLoginStatus = LaunchAtLoginService.currentStatus()
    }

    func refreshCoreInfo() async {
        do {
            coreInfo = try await BinaryManager.shared.inspectCore(preference: settings.coreSourcePreference)
            coreErrorMessage = nil
        } catch {
            coreInfo = nil
            coreErrorMessage = error.localizedDescription
        }
    }

    func updateSettings(_ newSettings: AppSettings) {
        let oldCorePref = settings.coreSourcePreference
        settings = newSettings
        StorageService.shared.saveSettings(settings)
        applyAppearance()
        if settings.enableNotifications {
            NotificationService.shared.requestAuthorizationIfNeeded()
        }
        if oldCorePref != newSettings.coreSourcePreference {
            Task {
                await refreshCoreInfo()
            }
        }
    }

    // MARK: - 測速控制

    func startTest(preset: TestPreset) {
        guard !isRunning else { return }

        selectedPresetID = preset.id
        activePresetID = preset.id
        activePresetName = preset.name
        lastErrorMessage = nil
        lastEmptyFilterWarning = false
        elapsedSeconds = 0
        latencyCompleted = 0
        latencyTotal = 0
        latencyAvailable = nil
        latencyFinished = false
        downloadCompleted = 0
        downloadTotal = preset.disableDownload ? 0 : preset.downloadCount
        downloadFinished = false
        currentPresetDisableDownload = preset.disableDownload
        phase = .preparing

        let targetIPList = resolveIPList(for: preset)
        guard let targetIPList else {
            let msg = "找不到對應的 IP 清單，請先確認預設清單設定。"
            lastErrorMessage = msg
            phase = .failed(msg)
            activePresetID = nil
            return
        }

        let startDate = Date()
        startElapsedTimer(from: startDate)

        runTask = Task { [weak self] in
            guard let self else { return }
            do {
                let resolved = try BinaryManager.shared.resolveExecutable(preference: self.settings.coreSourcePreference)
                let output = try await self.runner.run(
                    executableURL: resolved.url,
                    preset: preset,
                    ipList: targetIPList,
                    onPhaseUpdate: { [weak self] updatedPhase in
                        Task { @MainActor [weak self] in
                            guard let self, self.isRunning else { return }
                            self.applyPhaseProgress(updatedPhase)
                        }
                    }
                )

                self.stopElapsedTimer()
                let duration = Date().timeIntervalSince(startDate)
                self.elapsedSeconds = duration

                if output.wasCancelled {
                    self.phase = .cancelled
                    self.activePresetID = nil
                    return
                }

                self.latencyFinished = true
                if self.latencyTotal > 0 {
                    self.latencyCompleted = self.latencyTotal
                }
                self.downloadFinished = !preset.disableDownload
                if !preset.disableDownload && self.downloadTotal > 0 {
                    self.downloadCompleted = self.downloadTotal
                }
                self.latestResults = output.nodes
                self.lastRunDate = Date()
                self.lastEmptyFilterWarning = output.nodes.isEmpty
                self.phase = .completed
                self.activePresetID = nil

                let record = TestHistoryRecord(
                    id: UUID(),
                    executedAt: Date(),
                    presetName: preset.name,
                    presetSnapshot: preset,
                    ipListName: targetIPList.name,
                    durationSeconds: duration,
                    results: output.nodes
                )
                self.history.insert(record, at: 0)
                if self.history.count > 100 {
                    self.history = Array(self.history.prefix(100))
                }
                StorageService.shared.saveHistory(self.history)

                if self.settings.enableNotifications {
                    NotificationService.shared.sendTestCompletedNotification(
                        presetName: preset.name,
                        results: output.nodes,
                        language: self.settings.language
                    )
                }
            } catch {
                self.stopElapsedTimer()
                let message = error.localizedDescription
                self.lastErrorMessage = message
                self.phase = .failed(message)
                self.activePresetID = nil
            }
        }
    }

    func cancelTest() {
        guard isRunning else { return }
        runner.cancel()
        stopElapsedTimer()
        phase = .cancelled
        activePresetID = nil
    }

    func resolveIPList(for preset: TestPreset) -> IPList? {
        if let listID = preset.ipListID,
           let matched = ipLists.first(where: { $0.id == listID }) {
            return matched
        }
        return ipLists.first(where: { $0.id == IPList.builtInIPv4ID }) ?? ipLists.first
    }

    private func applyPhaseProgress(_ updatedPhase: SpeedTestPhase) {
        phase = updatedPhase
        switch updatedPhase {
        case .latencyTesting(let completed, let total, let available):
            if total > 0 {
                latencyTotal = total
                latencyCompleted = completed
            }
            if let available {
                latencyAvailable = available
            }
        case .downloadTesting(let completed, let total):
            latencyFinished = true
            if latencyTotal > 0 {
                latencyCompleted = latencyTotal
            }
            if total > 0 {
                downloadTotal = total
            }
            downloadCompleted = completed
        case .parsing:
            latencyFinished = true
            if latencyTotal > 0 {
                latencyCompleted = latencyTotal
            }
            if !currentPresetDisableDownload {
                downloadFinished = true
                if downloadTotal > 0 {
                    downloadCompleted = downloadTotal
                }
            }
        default:
            break
        }
    }

    // MARK: - 預設管理 (CRUD)

    func nextCustomPresetName() -> String {
        let baseName = "自訂預設"
        let existingNames = Set(presets.map(\.name))
        var candidateName = baseName
        var suffix = 2
        while existingNames.contains(candidateName) {
            candidateName = "\(baseName) \(suffix)"
            suffix += 1
        }
        return candidateName
    }

    func addPreset(_ preset: TestPreset) {
        presets.append(preset)
        StorageService.shared.savePresets(presets)
    }

    @discardableResult
    func createNewPreset() -> TestPreset {
        let newPreset = TestPreset(
            id: UUID(),
            name: nextCustomPresetName(),
            subtitle: "自訂測速策略",
            iconName: "wand.and.stars",
            isBuiltIn: false,
            pingMode: .tcping,
            threads: 200,
            pingCount: 4,
            maxLossRate: 0.25,
            downloadCount: 5,
            downloadTimeSec: 8,
            minSpeedMBps: 1.0,
            ipListID: IPList.builtInIPv4ID
        )
        addPreset(newPreset)
        return newPreset
    }

    func updatePreset(_ updated: TestPreset) {
        guard let index = presets.firstIndex(where: { $0.id == updated.id }) else { return }
        presets[index] = updated
        StorageService.shared.savePresets(presets)
    }

    @discardableResult
    func duplicatePreset(_ preset: TestPreset) -> TestPreset {
        var copy = preset
        copy.id = UUID()
        copy.isBuiltIn = false
        copy.name = "\(preset.name) 副本"
        presets.append(copy)
        StorageService.shared.savePresets(presets)
        return copy
    }

    func deletePreset(id: UUID) {
        guard presets.count > 1 else { return }
        presets.removeAll { $0.id == id }
        if selectedPresetID == id {
            selectedPresetID = presets.first?.id
        }
        StorageService.shared.savePresets(presets)
    }

    func resetBuiltInPresets() {
        let customPresets = presets.filter { !$0.isBuiltIn }
        presets = TestPreset.builtInPresets + customPresets
        if selectedPreset == nil {
            selectedPresetID = presets.first?.id
        }
        StorageService.shared.savePresets(presets)
    }

    // MARK: - IP 清單管理

    @discardableResult
    func addIPList(name: String, ipVersion: IPVersion, content: String) -> IPList {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = IPList(
            id: UUID(),
            name: trimmed.isEmpty ? "自訂清單" : trimmed,
            ipVersion: ipVersion,
            isBuiltIn: false,
            content: content,
            updatedAt: Date()
        )
        ipLists.append(list)
        StorageService.shared.saveIPLists(ipLists)
        return list
    }

    func updateIPList(_ updated: IPList) {
        guard let index = ipLists.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        copy.updatedAt = Date()
        ipLists[index] = copy
        StorageService.shared.saveIPLists(ipLists)
    }

    func deleteIPList(id: UUID) {
        guard let target = ipLists.first(where: { $0.id == id }), !target.isBuiltIn else { return }
        ipLists.removeAll { $0.id == id }
        StorageService.shared.saveIPLists(ipLists)

        var presetChanged = false
        for i in presets.indices where presets[i].ipListID == id {
            presets[i].ipListID = nil
            presetChanged = true
        }
        if presetChanged {
            StorageService.shared.savePresets(presets)
        }
    }

    func resetBuiltInIPLists() {
        let seeded = IPListManager.shared.seedBuiltInLists()
        let customLists = ipLists.filter { !$0.isBuiltIn }
        ipLists = seeded + customLists
        StorageService.shared.saveIPLists(ipLists)
        ipListUpdateError = nil
        ipListUpdateMessage = "已恢復封包內建官方 IP 清單"
    }

    // MARK: - 核心與 IP 清單線上更新

    func checkForCoreUpdate() async {
        guard !isCheckingCoreUpdate, !isInstallingCoreUpdate else { return }
        isCheckingCoreUpdate = true
        coreUpdateErrorMessage = nil
        coreUpdateStatusMessage = nil
        defer { isCheckingCoreUpdate = false }

        do {
            let release = try await BinaryManager.shared.checkLatestRelease()
            latestCoreRelease = release
            if let current = coreInfo, BinaryManager.isVersion(release.version, newerThan: current.version) {
                coreUpdateStatusMessage = "發現新版本 \(release.version)（目前：\(current.version)）"
            } else {
                coreUpdateStatusMessage = "目前已是最新版本（\(release.version)）"
            }
        } catch {
            coreUpdateErrorMessage = error.localizedDescription
        }
    }

    func installCoreUpdate() async {
        guard !isInstallingCoreUpdate, !isRunning else { return }
        isInstallingCoreUpdate = true
        coreUpdateErrorMessage = nil
        coreUpdateStatusMessage = nil
        defer { isInstallingCoreUpdate = false }

        do {
            let release: CoreReleaseInfo
            if let cached = latestCoreRelease {
                release = cached
            } else {
                release = try await BinaryManager.shared.checkLatestRelease()
                latestCoreRelease = release
            }

            let installed = try await BinaryManager.shared.downloadAndInstallUpdate(from: release)
            if settings.coreSourcePreference != .autoPreferUpdated {
                var updated = settings
                updated.coreSourcePreference = .autoPreferUpdated
                settings = updated
                StorageService.shared.saveSettings(updated)
            }
            coreInfo = installed
            coreErrorMessage = nil
            coreUpdateStatusMessage = "核心已更新至 \(installed.version)（\(installed.source.displayName)）"
        } catch {
            coreUpdateErrorMessage = error.localizedDescription
        }
    }

    func revertToBundledCore() async {
        guard !isInstallingCoreUpdate, !isRunning else { return }
        coreUpdateErrorMessage = nil
        do {
            try BinaryManager.shared.removeUpdatedBinary()
            await refreshCoreInfo()
            coreUpdateStatusMessage = "已還原為封包保底版核心"
        } catch {
            coreUpdateErrorMessage = error.localizedDescription
        }
    }

    func updateOfficialIPListsOnline() async {
        guard !isUpdatingOfficialIPLists, !isRunning else { return }
        isUpdatingOfficialIPLists = true
        ipListUpdateError = nil
        ipListUpdateMessage = nil
        defer { isUpdatingOfficialIPLists = false }

        do {
            let result = try await IPListManager.shared.fetchOfficialIPLists()
            let now = Date()

            if let v4Index = ipLists.firstIndex(where: { $0.id == IPList.builtInIPv4ID }) {
                ipLists[v4Index].content = result.ipv4Content
                ipLists[v4Index].updatedAt = now
            } else {
                ipLists.insert(
                    IPList(
                        id: IPList.builtInIPv4ID,
                        name: "官方預設 IPv4 (ip.txt)",
                        ipVersion: .ipv4,
                        isBuiltIn: true,
                        content: result.ipv4Content,
                        updatedAt: now
                    ),
                    at: 0
                )
            }

            if let v6Index = ipLists.firstIndex(where: { $0.id == IPList.builtInIPv6ID }) {
                ipLists[v6Index].content = result.ipv6Content
                ipLists[v6Index].updatedAt = now
            } else {
                let insertPos = min(1, ipLists.count)
                ipLists.insert(
                    IPList(
                        id: IPList.builtInIPv6ID,
                        name: "官方預設 IPv6 (ipv6.txt)",
                        ipVersion: .ipv6,
                        isBuiltIn: true,
                        content: result.ipv6Content,
                        updatedAt: now
                    ),
                    at: insertPos
                )
            }

            StorageService.shared.saveIPLists(ipLists)
            ipListUpdateMessage = "已線上更新官方清單（IPv4 \(result.ipv4Count) 筆 · IPv6 \(result.ipv6Count) 筆 · 來源：\(result.sourceName)）"
        } catch {
            ipListUpdateError = error.localizedDescription
        }
    }

    // MARK: - 歷史紀錄管理

    func deleteHistoryRecord(id: UUID) {
        history.removeAll { $0.id == id }
        StorageService.shared.saveHistory(history)
    }

    func clearAllHistory() {
        history.removeAll()
        StorageService.shared.saveHistory(history)
    }

    // MARK: - 剪貼簿操作

    func copyIP(_ ip: String, feedbackID: String) {
        copyText(ip, feedbackID: feedbackID)
    }

    func copyTopNodes(count: Int, feedbackID: String = "copy-top") {
        copyNodes(latestResults, count: count, feedbackID: feedbackID)
    }

    func copyNodes(_ nodes: [SpeedTestNode], count: Int, feedbackID: String) {
        let slice = nodes.prefix(max(1, count))
        guard !slice.isEmpty else { return }
        let joined = slice.map(\.ip).joined(separator: "\n")
        copyText(joined, feedbackID: feedbackID)
    }

    private func copyText(_ text: String, feedbackID: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        copiedIndicatorID = feedbackID
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            if self?.copiedIndicatorID == feedbackID {
                self?.copiedIndicatorID = nil
            }
        }
    }

    // MARK: - 計時器

    private func startElapsedTimer(from startDate: Date) {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, let self, self.isRunning else { break }
                self.elapsedSeconds = Date().timeIntervalSince(startDate)
            }
        }
    }

    private func stopElapsedTimer() {
        timerTask?.cancel()
        timerTask = nil
    }
}
