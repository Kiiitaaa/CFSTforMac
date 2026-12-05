import Foundation

/// 延遲測速模式
enum PingMode: String, Codable, CaseIterable, Sendable {
    case tcping
    case httping

    var displayName: String {
        switch self {
        case .tcping: return "TCPing"
        case .httping: return "HTTPing"
        }
    }
}

/// 測速預設模型，對應 CloudflareST CLI 的各項參數
struct TestPreset: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var subtitle: String
    var iconName: String
    var isBuiltIn: Bool

    // MARK: - 延遲測速模式
    var pingMode: PingMode
    var httpingCode: Int?
    var cfColo: String

    // MARK: - 延遲與丟包參數
    var threads: Int
    var pingCount: Int
    var maxLatencyMs: Int?
    var minLatencyMs: Int?
    var maxLossRate: Double?

    // MARK: - 下載測速參數
    var disableDownload: Bool
    var downloadCount: Int
    var downloadTimeSec: Int
    var minSpeedMBps: Double?
    var customURL: String
    var port: Int

    // MARK: - 進階與清單綁定
    var testAllIPs: Bool
    var extraArgs: String
    var ipListID: UUID?

    init(
        id: UUID = UUID(),
        name: String,
        subtitle: String = "",
        iconName: String = "bolt.fill",
        isBuiltIn: Bool = false,
        pingMode: PingMode = .tcping,
        httpingCode: Int? = nil,
        cfColo: String = "",
        threads: Int = 200,
        pingCount: Int = 4,
        maxLatencyMs: Int? = nil,
        minLatencyMs: Int? = nil,
        maxLossRate: Double? = nil,
        disableDownload: Bool = false,
        downloadCount: Int = 10,
        downloadTimeSec: Int = 10,
        minSpeedMBps: Double? = nil,
        customURL: String = "",
        port: Int = 443,
        testAllIPs: Bool = false,
        extraArgs: String = "",
        ipListID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.iconName = iconName
        self.isBuiltIn = isBuiltIn
        self.pingMode = pingMode
        self.httpingCode = httpingCode
        self.cfColo = cfColo
        self.threads = threads
        self.pingCount = pingCount
        self.maxLatencyMs = maxLatencyMs
        self.minLatencyMs = minLatencyMs
        self.maxLossRate = maxLossRate
        self.disableDownload = disableDownload
        self.downloadCount = downloadCount
        self.downloadTimeSec = downloadTimeSec
        self.minSpeedMBps = minSpeedMBps
        self.customURL = customURL
        self.port = port
        self.testAllIPs = testAllIPs
        self.extraArgs = extraArgs
        self.ipListID = ipListID
    }

    /// 組合傳遞給 cfst CLI 的參數陣列
    func buildArguments(ipFilePath: String, outputCSVPath: String) -> [String] {
        var args: [String] = []

        args.append(contentsOf: ["-f", ipFilePath])
        args.append(contentsOf: ["-o", outputCSVPath])
        args.append(contentsOf: ["-p", "0"])

        if threads != 200 {
            args.append(contentsOf: ["-n", String(max(1, min(1000, threads)))])
        }
        if pingCount != 4 {
            args.append(contentsOf: ["-t", String(max(1, pingCount))])
        }
        if port != 443 {
            args.append(contentsOf: ["-tp", String(port)])
        }

        let trimmedURL = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedURL.isEmpty {
            args.append(contentsOf: ["-url", trimmedURL])
        }

        if pingMode == .httping {
            args.append("-httping")
            if let code = httpingCode {
                args.append(contentsOf: ["-httping-code", String(code)])
            }
            let trimmedColo = cfColo.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedColo.isEmpty {
                args.append(contentsOf: ["-cfcolo", trimmedColo])
            }
        }

        if let maxLatencyMs {
            args.append(contentsOf: ["-tl", String(maxLatencyMs)])
        }
        if let minLatencyMs {
            args.append(contentsOf: ["-tll", String(minLatencyMs)])
        }
        if let maxLossRate {
            args.append(contentsOf: ["-tlr", String(format: "%.2f", maxLossRate)])
        }

        if disableDownload {
            args.append("-dd")
        } else {
            if downloadCount != 10 {
                args.append(contentsOf: ["-dn", String(max(1, downloadCount))])
            }
            if downloadTimeSec != 10 {
                args.append(contentsOf: ["-dt", String(max(1, downloadTimeSec))])
            }
            if let minSpeedMBps, minSpeedMBps > 0 {
                args.append(contentsOf: ["-sl", String(format: "%.2f", minSpeedMBps)])
            }
        }

        if testAllIPs {
            args.append("-allip")
        }

        let extraTokens = Self.tokenizeArguments(extraArgs)
        args.append(contentsOf: extraTokens)

        return args
    }

    /// 供介面顯示的 CLI 指令預覽
    var commandPreview: String {
        let args = buildArguments(ipFilePath: "ip.txt", outputCSVPath: "result.csv")
        return (["cfst"] + args).joined(separator: " ")
    }

    /// 簡易引號感知參數切分
    static func tokenizeArguments(_ raw: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inSingleQuote = false
        var inDoubleQuote = false

        for ch in raw {
            if ch == "'" && !inDoubleQuote {
                inSingleQuote.toggle()
            } else if ch == "\"" && !inSingleQuote {
                inDoubleQuote.toggle()
            } else if ch.isWhitespace && !inSingleQuote && !inDoubleQuote {
                if !current.isEmpty {
                    result.append(current)
                    current.removeAll()
                }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    // MARK: - 內建三大預設

    static let quickPresetID = UUID(uuidString: "11111111-1111-1111-1111-111111111101")!
    static let streamingPresetID = UUID(uuidString: "11111111-1111-1111-1111-111111111102")!
    static let highSpeedPresetID = UUID(uuidString: "11111111-1111-1111-1111-111111111103")!

    static let builtInPresets: [TestPreset] = [
        TestPreset(
            id: quickPresetID,
            name: "快速優選",
            subtitle: "高併發快測 · 過濾無效節點 (≥ 1 MB/s)",
            iconName: "bolt.fill",
            isBuiltIn: true,
            pingMode: .tcping,
            threads: 300,
            pingCount: 4,
            maxLossRate: 0.25,
            downloadCount: 3,
            downloadTimeSec: 5,
            minSpeedMBps: 1.0,
            ipListID: IPList.builtInIPv4ID
        ),
        TestPreset(
            id: streamingPresetID,
            name: "串流影音",
            subtitle: "零丟包、低延遲 ≤ 200ms",
            iconName: "play.tv.fill",
            isBuiltIn: true,
            pingMode: .tcping,
            threads: 200,
            pingCount: 4,
            maxLatencyMs: 200,
            maxLossRate: 0.0,
            downloadCount: 5,
            downloadTimeSec: 8,
            minSpeedMBps: 5.0,
            ipListID: IPList.builtInIPv4ID
        ),
        TestPreset(
            id: highSpeedPresetID,
            name: "高速下載",
            subtitle: "最大頻寬優先、目標 ≥ 10 MB/s",
            iconName: "arrow.down.circle.fill",
            isBuiltIn: true,
            pingMode: .tcping,
            threads: 200,
            pingCount: 4,
            downloadCount: 10,
            downloadTimeSec: 10,
            minSpeedMBps: 10.0,
            ipListID: IPList.builtInIPv4ID
        )
    ]
}
