import SwiftUI

/// 預設管理與視覺化 CLI 參數編輯器
struct PresetsEditorView: View {
    @Bindable var store: AppStore
    @State private var editingPresetID: UUID? = nil
    @State private var customDraft = PresetDraft()
    @State private var editingDraft = PresetDraft()
    @State private var isSyncingDraft = false
    @State private var showParameterGuide = true
    @State private var showResetAlert = false

    private var selectedPreset: TestPreset? {
        guard let id = editingPresetID else { return nil }
        return store.presets.first { $0.id == id }
    }

    private var isEditingExisting: Bool {
        selectedPreset != nil
    }

    private var activeDraftBinding: Binding<PresetDraft> {
        Binding(
            get: { isEditingExisting ? editingDraft : customDraft },
            set: { newValue in
                if isEditingExisting {
                    editingDraft = newValue
                } else {
                    customDraft = newValue
                }
            }
        )
    }

    private var previewPreset: TestPreset {
        if let selected = selectedPreset {
            return editingDraft.toTestPreset(
                fallbackName: selected.name,
                id: selected.id,
                isBuiltIn: selected.isBuiltIn
            )
        } else {
            return customDraft.toTestPreset(
                fallbackName: store.nextCustomPresetName(),
                id: UUID(),
                isBuiltIn: false
            )
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topActionBar
            Divider()

            if showParameterGuide {
                parameterGuideBanner
                Divider()
            }

            HStack(spacing: 0) {
                presetSidebarList
                    .frame(width: 245)

                Divider()

                presetDetailEditor
            }
        }
        .onChange(of: editingDraft) { _, newDraft in
            guard !isSyncingDraft, let selected = selectedPreset else { return }
            let updated = newDraft.toTestPreset(
                fallbackName: selected.name,
                id: selected.id,
                isBuiltIn: selected.isBuiltIn
            )
            store.updatePreset(updated)
        }
        .confirmationDialog(
            store.t("確定要恢復三個內建預設的原始參數嗎？（自訂預設會保留）"),
            isPresented: $showResetAlert,
            titleVisibility: .visible
        ) {
            Button(store.t("恢復內建預設"), role: .destructive) {
                store.resetBuiltInPresets()
                if let current = selectedPreset {
                    selectPreset(current)
                } else {
                    deselectToBlankCustomForm()
                }
            }
            Button(store.t("取消"), role: .cancel) {}
        }
    }

    // MARK: - 選取與切換模式

    private func selectPreset(_ preset: TestPreset) {
        isSyncingDraft = true
        editingPresetID = preset.id
        editingDraft = PresetDraft.from(preset)
        DispatchQueue.main.async {
            isSyncingDraft = false
        }
    }

    private func deselectToBlankCustomForm() {
        isSyncingDraft = true
        editingPresetID = nil
        DispatchQueue.main.async {
            isSyncingDraft = false
        }
    }

    private func startFreshBlankCustomForm() {
        isSyncingDraft = true
        editingPresetID = nil
        customDraft = PresetDraft()
        DispatchQueue.main.async {
            isSyncingDraft = false
        }
    }

    // MARK: - 頂部工具列

    private var topActionBar: some View {
        HStack(spacing: 12) {
            Text(store.t("共 \(store.presets.count) 組預設"))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showParameterGuide.toggle()
                }
            } label: {
                Label(
                    store.t(showParameterGuide ? "收合參數說明" : "展開參數說明"),
                    systemImage: showParameterGuide ? "chevron.up.circle" : "info.circle"
                )
                .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button(store.t("恢復內建預設")) {
                showResetAlert = true
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                startFreshBlankCustomForm()
            } label: {
                Label(store.t("新建預設"), systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture {
            deselectToBlankCustomForm()
        }
    }

    // MARK: - 頂部 CLI 參數說明欄

    private var parameterGuideBanner: some View {
        let items: [(flag: String, desc: String)] = [
            ("-n", "延遲併發執行緒（推薦 200，越高越快）"),
            ("-t", "單 IP 延遲測速次數（推薦 4 次）"),
            ("-tl / -tll", "平均延遲上限／下限（ms）"),
            ("-tlr", "丟包率上限（0.00 零丟包，0.25 ≤ 25%）"),
            ("-dn", "挑選延遲最低的前 N 個節點做下載測速"),
            ("-dt", "單節點下載測速時長（推薦 8 ~ 10 秒）"),
            ("-sl", "最低下載速度門檻（MB/s，過濾無效低速 IP）"),
            ("-dd", "停用下載測速，僅測延遲並依延遲排序"),
            ("-httping", "改用 HTTP 請求測延遲（預設為 TCPing）"),
            ("-httping-code", "HTTPing 有效狀態碼（如 200）"),
            ("-cfcolo", "篩選機場三字碼地區（如 HKG,NRT，限 HTTPing）"),
            ("-tp / -url", "測速端口（預設 443）與自訂測速網址"),
            ("-allip", "測試清單內全部 IPv4 位址（不隨機抽樣）"),
            ("-f / -o / -p", "指定 IP 清單檔、輸出 CSV 與終端顯示筆數")
        ]

        let columns = [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "book.closed.fill")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                Text(store.t("CloudflareST 常用 CLI 參數速查"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 5) {
                ForEach(items, id: \.flag) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(item.flag)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.cfstEmerald)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.cfstEmerald.opacity(0.12)))

                        Text(store.t(item.desc))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.035))
        .contentShape(Rectangle())
        .onTapGesture {
            deselectToBlankCustomForm()
        }
    }

    // MARK: - 左側預設清單（可點擊空白處取消選取）

    private var presetSidebarList: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(store.presets) { preset in
                        presetSidebarRow(preset)
                    }
                }
                .padding(8)

                // 空白區域：點擊即取消選取，切回空白自訂模式
                Color.clear
                    .frame(maxWidth: .infinity, minHeight: 140)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        deselectToBlankCustomForm()
                    }
            }
            .background(
                Color.primary.opacity(0.02)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        deselectToBlankCustomForm()
                    }
            )

            Divider()

            HStack(spacing: 8) {
                Button {
                    if let current = selectedPreset {
                        let copied = store.duplicatePreset(current)
                        selectPreset(copied)
                    }
                } label: {
                    Label(store.t("複製"), systemImage: "plus.square.on.square")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(selectedPreset == nil)

                Spacer()

                Button(role: .destructive) {
                    if let current = selectedPreset {
                        store.deletePreset(id: current.id)
                        deselectToBlankCustomForm()
                    }
                } label: {
                    Label(store.t("刪除"), systemImage: "trash")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(selectedPreset == nil || store.presets.count <= 1)
            }
            .padding(10)
        }
    }

    private func presetSidebarRow(_ preset: TestPreset) -> some View {
        let isSelected = editingPresetID == preset.id

        return Button {
            selectPreset(preset)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: preset.iconName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(store.t(preset.name))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .lineLimit(1)

                        if preset.isBuiltIn {
                            Text(store.t("內建"))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule().fill(
                                        isSelected
                                            ? Color.white.opacity(0.24)
                                            : Color.accentColor.opacity(0.15)
                                    )
                                )
                        }
                    }

                    Text(preset.pingMode.displayName)
                        .font(.caption2)
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                }

                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 右側參數編輯表單

    private var presetDetailEditor: some View {
        let iconChoices = [
            "bolt.fill",
            "play.tv.fill",
            "arrow.down.circle.fill",
            "wand.and.stars",
            "hare.fill",
            "globe",
            "flame.fill",
            "antenna.radiowaves.left.and.right"
        ]
        let draft = activeDraftBinding
        let preview = previewPreset

        return Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: isEditingExisting ? "pencil.circle.fill" : "sparkles")
                            .foregroundStyle(isEditingExisting ? Color.accentColor : Color.cfstEmerald)
                        Text(
                            store.t(
                                isEditingExisting
                                    ? "正在編輯「\(selectedPreset?.name ?? "")」（變更即時儲存 · 點左側空白處切回空白自訂）"
                                    : "空白自訂模式（未選中任何預設 · 留空欄位將套用淺色推薦值）"
                            )
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        Spacer()
                    }

                    Text(preview.commandPreview)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.05)))

                    HStack(spacing: 8) {
                        if isEditingExisting {
                            Button(store.t("切回空白自訂")) {
                                deselectToBlankCustomForm()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Spacer()

                            Button {
                                store.startTest(preset: preview)
                            } label: {
                                Label(store.t(store.isRunning ? "測速進行中" : "以此預設測速"), systemImage: "play.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(store.isRunning)
                        } else {
                            Button(store.t("清空重填")) {
                                customDraft = PresetDraft()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Spacer()

                            Button {
                                store.startTest(preset: preview)
                            } label: {
                                Label(store.t(store.isRunning ? "測速進行中" : "直接試測"), systemImage: "play.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(store.isRunning)

                            Button {
                                let newPreset = customDraft.toTestPreset(
                                    fallbackName: store.nextCustomPresetName(),
                                    id: UUID(),
                                    isBuiltIn: false
                                )
                                store.addPreset(newPreset)
                                selectPreset(newPreset)
                            } label: {
                                Label(store.t("儲存為新預設"), systemImage: "checkmark.circle.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            } header: {
                Text(store.t("模式狀態與即時 CLI 指令預覽"))
            }

            Section(store.t("基本資訊")) {
                TextField(
                    store.t("預設名稱"),
                    text: draft.name,
                    prompt: Text(store.t("推薦填寫容易辨識的名稱，例如：香港低延遲")).foregroundStyle(.tertiary)
                )

                TextField(
                    store.t("簡介說明"),
                    text: draft.subtitle,
                    prompt: Text(store.t("選填，例如：零丟包、低延遲優先")).foregroundStyle(.tertiary)
                )

                LabeledContent(store.t("圖示")) {
                    HStack(spacing: 6) {
                        ForEach(iconChoices, id: \.self) { symbol in
                            let isSelected = draft.wrappedValue.iconName == symbol
                            Button {
                                draft.wrappedValue.iconName = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.system(size: 13))
                                    .frame(width: 28, height: 26)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.05))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 6)
                                                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1)
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Picker(store.t("綁定 IP 清單 (-f)"), selection: draft.ipListID) {
                    Text(store.t("推薦：官方預設 IPv4")).tag(UUID?.none)
                    ForEach(store.ipLists) { list in
                        Text(store.t("\(list.name) (\(list.entryCount)筆)")).tag(Optional(list.id))
                    }
                }
            }

            Section(store.t("延遲測速與過濾")) {
                Picker(store.t("測速模式"), selection: draft.pingMode) {
                    ForEach(PingMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if draft.wrappedValue.pingMode == .httping {
                    TextField(
                        store.t("有效 HTTP 狀態碼 (-httping-code)"),
                        text: draft.httpingCodeText,
                        prompt: Text(store.t("推薦 200（留空則允許 200 / 301 / 302）")).foregroundStyle(.tertiary)
                    )

                    TextField(
                        store.t("地區篩選 (-cfcolo)"),
                        text: draft.cfColo,
                        prompt: Text(store.t("推薦 HKG,NRT,SIN（留空不限地區）")).foregroundStyle(.tertiary)
                    )
                }

                TextField(
                    store.t("併發執行緒 (-n)"),
                    text: draft.threadsText,
                    prompt: Text(store.t("推薦 200（範圍 1 ~ 1000）")).foregroundStyle(.tertiary)
                )

                TextField(
                    store.t("單 IP 測速次數 (-t)"),
                    text: draft.pingCountText,
                    prompt: Text(store.t("推薦 4（單位：次）")).foregroundStyle(.tertiary)
                )

                TextField(
                    store.t("平均延遲上限 (-tl)"),
                    text: draft.maxLatencyText,
                    prompt: Text(store.t("推薦 200（單位 ms，留空不限）")).foregroundStyle(.tertiary)
                )

                TextField(
                    store.t("平均延遲下限 (-tll)"),
                    text: draft.minLatencyText,
                    prompt: Text(store.t("推薦 0（單位 ms，留空不限）")).foregroundStyle(.tertiary)
                )

                TextField(
                    store.t("丟包率上限 (-tlr)"),
                    text: draft.maxLossRateText,
                    prompt: Text(store.t("推薦 0.00 ~ 0.25（0.00 為零丟包，留空不限）")).foregroundStyle(.tertiary)
                )
            }

            Section(store.t("下載測速設定")) {
                Toggle(store.t("僅測延遲，停用下載測速 (-dd)"), isOn: draft.disableDownload)

                if !draft.wrappedValue.disableDownload {
                    TextField(
                        store.t("下載測速節點數 (-dn)"),
                        text: draft.downloadCountText,
                        prompt: Text(store.t("推薦 5 ~ 10（單位：個）")).foregroundStyle(.tertiary)
                    )

                    TextField(
                        store.t("單節點下載時長 (-dt)"),
                        text: draft.downloadTimeSecText,
                        prompt: Text(store.t("推薦 8 ~ 10（單位：秒）")).foregroundStyle(.tertiary)
                    )

                    TextField(
                        store.t("最低下載速度門檻 (-sl)"),
                        text: draft.minSpeedText,
                        prompt: Text(store.t("推薦 1.0 ~ 5.0（單位 MB/s，留空不限）")).foregroundStyle(.tertiary)
                    )
                }

                TextField(
                    store.t("測速端口 (-tp)"),
                    text: draft.portText,
                    prompt: Text(store.t("推薦 443")).foregroundStyle(.tertiary)
                )

                TextField(
                    store.t("自訂測速網址 (-url)"),
                    text: draft.customURL,
                    prompt: Text(store.t("留空將自動使用核心預設測速地址")).foregroundStyle(.tertiary)
                )
            }

            Section(store.t("進階選項")) {
                Toggle(store.t("測速全部 IPv4 位址 (-allip)"), isOn: draft.testAllIPs)

                TextField(
                    store.t("自訂額外 CLI 參數"),
                    text: draft.extraArgs,
                    prompt: Text(store.t("選填，例如：-debug")).foregroundStyle(.tertiary)
                )
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 編輯草稿模型（空白自訂狀態 + 淺色推薦值安全轉換）

private struct PresetDraft: Equatable {
    var name: String = ""
    var subtitle: String = ""
    var iconName: String = "wand.and.stars"
    var ipListID: UUID? = nil

    var pingMode: PingMode = .tcping
    var httpingCodeText: String = ""
    var cfColo: String = ""

    var threadsText: String = ""
    var pingCountText: String = ""
    var maxLatencyText: String = ""
    var minLatencyText: String = ""
    var maxLossRateText: String = ""

    var disableDownload: Bool = false
    var downloadCountText: String = ""
    var downloadTimeSecText: String = ""
    var minSpeedText: String = ""
    var portText: String = ""
    var customURL: String = ""

    var testAllIPs: Bool = false
    var extraArgs: String = ""

    static func from(_ preset: TestPreset) -> PresetDraft {
        PresetDraft(
            name: preset.name,
            subtitle: preset.subtitle,
            iconName: preset.iconName,
            ipListID: preset.ipListID,
            pingMode: preset.pingMode,
            httpingCodeText: preset.httpingCode.map(String.init) ?? "",
            cfColo: preset.cfColo,
            threadsText: String(preset.threads),
            pingCountText: String(preset.pingCount),
            maxLatencyText: preset.maxLatencyMs.map(String.init) ?? "",
            minLatencyText: preset.minLatencyMs.map(String.init) ?? "",
            maxLossRateText: preset.maxLossRate.map { String(format: "%.2f", $0) } ?? "",
            disableDownload: preset.disableDownload,
            downloadCountText: String(preset.downloadCount),
            downloadTimeSecText: String(preset.downloadTimeSec),
            minSpeedText: preset.minSpeedMBps.map { String(format: "%.1f", $0) } ?? "",
            portText: String(preset.port),
            customURL: preset.customURL,
            testAllIPs: preset.testAllIPs,
            extraArgs: preset.extraArgs
        )
    }

    func toTestPreset(fallbackName: String, id: UUID, isBuiltIn: Bool) -> TestPreset {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedThreads = clampInt(threadsText, defaultValue: 200, min: 1, max: 1000)
        let resolvedPingCount = clampInt(pingCountText, defaultValue: 4, min: 1, max: 50)
        let resolvedDownloadCount = clampInt(downloadCountText, defaultValue: 10, min: 1, max: 100)
        let resolvedDownloadTime = clampInt(downloadTimeSecText, defaultValue: 10, min: 1, max: 120)
        let resolvedPort = clampInt(portText, defaultValue: 443, min: 1, max: 65535)

        return TestPreset(
            id: id,
            name: trimmedName.isEmpty ? fallbackName : trimmedName,
            subtitle: subtitle.trimmingCharacters(in: .whitespacesAndNewlines),
            iconName: iconName,
            isBuiltIn: isBuiltIn,
            pingMode: pingMode,
            httpingCode: parseOptionalInt(httpingCodeText, min: 100, max: 599),
            cfColo: cfColo.trimmingCharacters(in: .whitespacesAndNewlines),
            threads: resolvedThreads,
            pingCount: resolvedPingCount,
            maxLatencyMs: parseOptionalInt(maxLatencyText, min: 1, max: 9999),
            minLatencyMs: parseOptionalInt(minLatencyText, min: 0, max: 9999),
            maxLossRate: parseOptionalDouble(maxLossRateText, min: 0.0, max: 1.0),
            disableDownload: disableDownload,
            downloadCount: resolvedDownloadCount,
            downloadTimeSec: resolvedDownloadTime,
            minSpeedMBps: parseOptionalDouble(minSpeedText, min: 0.0, max: 10000.0),
            customURL: customURL.trimmingCharacters(in: .whitespacesAndNewlines),
            port: resolvedPort,
            testAllIPs: testAllIPs,
            extraArgs: extraArgs.trimmingCharacters(in: .whitespacesAndNewlines),
            ipListID: ipListID
        )
    }

    private func clampInt(_ raw: String, defaultValue: Int, min minVal: Int, max maxVal: Int) -> Int {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = Int(trimmed) else { return defaultValue }
        return Swift.max(minVal, Swift.min(maxVal, parsed))
    }

    private func parseOptionalInt(_ raw: String, min minVal: Int, max maxVal: Int) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let parsed = Int(trimmed) else { return nil }
        return Swift.max(minVal, Swift.min(maxVal, parsed))
    }

    private func parseOptionalDouble(_ raw: String, min minVal: Double, max maxVal: Double) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let parsed = Double(trimmed) else { return nil }
        return Swift.max(minVal, Swift.min(maxVal, parsed))
    }
}
