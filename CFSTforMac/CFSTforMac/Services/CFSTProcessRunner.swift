import Foundation

/// 測速執行階段與即時進度
enum SpeedTestPhase: Equatable, Sendable {
    case idle
    case preparing
    case latencyTesting(completed: Int, total: Int, available: Int?)
    case downloadTesting(completed: Int, total: Int)
    case parsing
    case completed
    case cancelled
    case failed(String)

    var isRunning: Bool {
        switch self {
        case .preparing, .latencyTesting, .downloadTesting, .parsing:
            return true
        case .idle, .completed, .cancelled, .failed:
            return false
        }
    }

    var progress: Double? {
        switch self {
        case .latencyTesting(let completed, let total, _),
             .downloadTesting(let completed, let total):
            guard total > 0 else { return nil }
            return min(1.0, max(0.0, Double(completed) / Double(total)))
        default:
            return nil
        }
    }

    var statusText: String {
        switch self {
        case .idle:
            return "準備就緒，選擇預設即可測速"
        case .preparing:
            return "正在初始化核心與 IP 清單…"
        case .latencyTesting(let completed, let total, let available):
            let base = total > 0 ? "延遲測速中 (\(completed)/\(total))" : "延遲測速中…"
            if let available {
                return "\(base) · 可用 \(available)"
            }
            return base
        case .downloadTesting(let completed, let total):
            return total > 0 ? "下載測速中 (\(completed)/\(total))" : "下載測速中…"
        case .parsing:
            return "正在整理測速結果…"
        case .completed:
            return "測速完成"
        case .cancelled:
            return "已停止測速"
        case .failed(let message):
            return "測速失敗：\(message)"
        }
    }
}

enum ProcessRunnerError: LocalizedError, Sendable {
    case launchFailed(String)
    case nonZeroExit(Int32, String)

    var errorDescription: String? {
        switch self {
        case .launchFailed(let detail):
            return "無法啟動 cfst 核心：\(detail)"
        case .nonZeroExit(let code, let tail):
            if tail.isEmpty {
                return "cfst 異常結束（退出碼 \(code)）"
            }
            return "cfst 異常結束（退出碼 \(code)）：\(tail)"
        }
    }
}

/// 透過 NSLock 保護子行程狀態與雙串流輸出緩衝區，符合 Swift 6 併發安全
private final class ProcessSessionBox: @unchecked Sendable {
    private enum Stage {
        case latency
        case download
    }

    private let lock = NSLock()
    private var process: Process?
    private var isCancelled = false
    private var stdoutBuffer = ""
    private var stderrBuffer = ""
    private var currentStage: Stage = .latency
    private var plannedDownloadTotal: Int = 0
    private var lastEmittedPhase: SpeedTestPhase?
    private var recentLines: [String] = []

    func attach(_ process: Process) {
        lock.lock()
        self.process = process
        lock.unlock()
    }

    func markCancelledAndTerminate() {
        lock.lock()
        isCancelled = true
        let proc = process
        lock.unlock()
        if let proc, proc.isRunning {
            proc.terminate()
        }
    }

    var cancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isCancelled
    }

    func appendStdout(_ data: Data) -> [SpeedTestPhase] {
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            return []
        }

        lock.lock()
        defer { lock.unlock() }

        stdoutBuffer.append(text)
        var emitted: [SpeedTestPhase] = []

        while let range = stdoutBuffer.rangeOfCharacter(from: CharacterSet(charactersIn: "\r\n")) {
            let line = String(stdoutBuffer[..<range.lowerBound])
            stdoutBuffer.removeSubrange(..<range.upperBound)
            if let phase = parseStdoutLineLocked(line) {
                recordIfNewLocked(phase, into: &emitted)
            }
        }

        let cleanTail = Self.stripANSI(stdoutBuffer).trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTail.isEmpty, let phase = parseStdoutLineLocked(cleanTail) {
            // 僅在進入明確階段標題時立即推送並清空，避免重複觸發
            if cleanTail.contains("开始延迟测速") || cleanTail.contains("開始延遲測速")
                || cleanTail.contains("开始下载测速") || cleanTail.contains("開始下載測速") {
                stdoutBuffer.removeAll()
                recordIfNewLocked(phase, into: &emitted)
            }
        }

        return emitted
    }

    func appendStderr(_ data: Data) -> [SpeedTestPhase] {
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            return []
        }

        lock.lock()
        defer { lock.unlock() }

        stderrBuffer.append(text)
        var emitted: [SpeedTestPhase] = []

        // 切分已完成的 \r / \n 片段
        while let range = stderrBuffer.rangeOfCharacter(from: CharacterSet(charactersIn: "\r\n")) {
            let line = String(stderrBuffer[..<range.lowerBound])
            stderrBuffer.removeSubrange(..<range.upperBound)
            if let phase = parseStderrFrameLocked(line) {
                recordIfNewLocked(phase, into: &emitted)
            }
        }

        // cheggaaa/pb 經常送出不帶換行或歸位符的最新進度，立即解析當前尾部片段
        if !stderrBuffer.isEmpty, let phase = parseStderrFrameLocked(stderrBuffer) {
            recordIfNewLocked(phase, into: &emitted)
        }

        if stderrBuffer.count > 2048 {
            stderrBuffer = String(stderrBuffer.suffix(512))
        }

        return emitted
    }

    func flushRemaining() -> [SpeedTestPhase] {
        lock.lock()
        defer { lock.unlock() }
        var emitted: [SpeedTestPhase] = []

        if !stdoutBuffer.isEmpty {
            let line = stdoutBuffer
            stdoutBuffer.removeAll()
            if let phase = parseStdoutLineLocked(line) {
                recordIfNewLocked(phase, into: &emitted)
            }
        }
        if !stderrBuffer.isEmpty {
            let line = stderrBuffer
            stderrBuffer.removeAll()
            if let phase = parseStderrFrameLocked(line) {
                recordIfNewLocked(phase, into: &emitted)
            }
        }
        return emitted
    }

    var tailOutput: String {
        lock.lock()
        defer { lock.unlock() }
        return recentLines.suffix(3).joined(separator: " ")
    }

    private func recordIfNewLocked(_ phase: SpeedTestPhase, into list: inout [SpeedTestPhase]) {
        if lastEmittedPhase != phase {
            lastEmittedPhase = phase
            list.append(phase)
        }
    }

    private func parseStdoutLineLocked(_ rawLine: String) -> SpeedTestPhase? {
        let trimmed = Self.stripANSI(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        recentLines.append(trimmed)
        if recentLines.count > 20 {
            recentLines.removeFirst(recentLines.count - 20)
        }

        if trimmed.contains("开始延迟测速") || trimmed.contains("開始延遲測速") {
            currentStage = .latency
            return .latencyTesting(completed: 0, total: 0, available: nil)
        }

        if trimmed.contains("开始下载测速") || trimmed.contains("開始下載測速") {
            currentStage = .download
            if let target = Self.extractDownloadTarget(from: trimmed) {
                plannedDownloadTotal = target
            }
            return .downloadTesting(completed: 0, total: plannedDownloadTotal)
        }

        if let counts = Self.extractCounts(from: trimmed) {
            switch currentStage {
            case .latency:
                let available = Self.extractAvailableCount(from: trimmed)
                return .latencyTesting(completed: counts.completed, total: counts.total, available: available)
            case .download:
                return .downloadTesting(completed: counts.completed, total: counts.total)
            }
        }

        return nil
    }

    private func parseStderrFrameLocked(_ rawFrame: String) -> SpeedTestPhase? {
        let trimmed = Self.stripANSI(rawFrame).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        guard let counts = Self.extractCounts(from: trimmed) else {
            return nil
        }

        let available = Self.extractAvailableCount(from: trimmed)

        // 若已進入下載階段，忽略延遲進度條殘留的「可用: N」幀
        if currentStage == .download && available != nil {
            return nil
        }

        switch currentStage {
        case .latency:
            return .latencyTesting(completed: counts.completed, total: counts.total, available: available)
        case .download:
            let total = counts.total > 0 ? counts.total : plannedDownloadTotal
            return .downloadTesting(completed: counts.completed, total: total)
        }
    }

    private static func stripANSI(_ input: String) -> String {
        input.replacingOccurrences(
            of: #"\u{001B}\[[0-9;?]*[A-Za-z]"#,
            with: "",
            options: .regularExpression
        )
    }

    private static func extractDownloadTarget(from line: String) -> Int? {
        let patterns = [
            #"下载测速数量[:：]\s*(\d+)"#,
            #"所需[:：]\s*(\d+)"#,
            #"下载测速队列[:：]\s*(\d+)"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)
            if let match = regex.firstMatch(in: line, range: nsRange),
               let r1 = Range(match.range(at: 1), in: line),
               let value = Int(line[r1]), value > 0 {
                return value
            }
        }
        return nil
    }

    private static func extractCounts(from line: String) -> (completed: Int, total: Int)? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d+)\s*/\s*(\d+)"#) else {
            return nil
        }
        let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)
        let matches = regex.matches(in: line, range: nsRange)
        guard let match = matches.last,
              let r1 = Range(match.range(at: 1), in: line),
              let r2 = Range(match.range(at: 2), in: line),
              let completed = Int(line[r1]),
              let total = Int(line[r2]),
              total > 0,
              completed <= total else {
            return nil
        }
        return (completed, total)
    }

    private static func extractAvailableCount(from line: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #"可用[:：]\s*(\d+)"#) else {
            return nil
        }
        let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)
        let matches = regex.matches(in: line, range: nsRange)
        guard let match = matches.last,
              let r1 = Range(match.range(at: 1), in: line),
              let count = Int(line[r1]) else {
            return nil
        }
        return count
    }
}

/// 負責執行 cfst 子行程、串流解析進度與讀取 result.csv
final class CFSTProcessRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var activeSession: ProcessSessionBox?

    func cancel() {
        let session = lock.withLock { activeSession }
        session?.markCancelledAndTerminate()
    }

    private func setActiveSession(_ session: ProcessSessionBox?) {
        lock.withLock {
            activeSession = session
        }
    }

    func run(
        executableURL: URL,
        preset: TestPreset,
        ipList: IPList,
        onPhaseUpdate: @escaping @Sendable (SpeedTestPhase) -> Void
    ) async throws -> (nodes: [SpeedTestNode], wasCancelled: Bool) {
        let runDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("cfst-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: runDirectory, withIntermediateDirectories: true)

        let ipFileURL = try IPListManager.shared.writeTempIPFile(for: ipList, inside: runDirectory)
        let outputCSVURL = runDirectory.appendingPathComponent("result.csv")
        let arguments = preset.buildArguments(ipFilePath: ipFileURL.path, outputCSVPath: outputCSVURL.path)
        let shouldFilterZeroSpeed = !preset.disableDownload

        let session = ProcessSessionBox()
        setActiveSession(session)

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                defer {
                    self.setActiveSession(nil)
                    try? FileManager.default.removeItem(at: runDirectory)
                }

                let process = Process()
                process.executableURL = executableURL
                process.arguments = arguments
                process.currentDirectoryURL = runDirectory

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                session.attach(process)

                let stdoutHandle = stdoutPipe.fileHandleForReading
                let stderrHandle = stderrPipe.fileHandleForReading

                stdoutHandle.readabilityHandler = { handle in
                    let data = handle.availableData
                    guard !data.isEmpty else { return }
                    for phase in session.appendStdout(data) {
                        onPhaseUpdate(phase)
                    }
                }

                stderrHandle.readabilityHandler = { handle in
                    let data = handle.availableData
                    guard !data.isEmpty else { return }
                    for phase in session.appendStderr(data) {
                        onPhaseUpdate(phase)
                    }
                }

                do {
                    try process.run()
                } catch {
                    stdoutHandle.readabilityHandler = nil
                    stderrHandle.readabilityHandler = nil
                    continuation.resume(throwing: ProcessRunnerError.launchFailed(error.localizedDescription))
                    return
                }

                process.waitUntilExit()
                stdoutHandle.readabilityHandler = nil
                stderrHandle.readabilityHandler = nil

                let remainingOut = stdoutHandle.readDataToEndOfFile()
                if !remainingOut.isEmpty {
                    for phase in session.appendStdout(remainingOut) {
                        onPhaseUpdate(phase)
                    }
                }
                let remainingErr = stderrHandle.readDataToEndOfFile()
                if !remainingErr.isEmpty {
                    for phase in session.appendStderr(remainingErr) {
                        onPhaseUpdate(phase)
                    }
                }
                for phase in session.flushRemaining() {
                    onPhaseUpdate(phase)
                }

                if session.cancelled {
                    continuation.resume(returning: ([], true))
                    return
                }

                if process.terminationStatus != 0 {
                    continuation.resume(
                        throwing: ProcessRunnerError.nonZeroExit(process.terminationStatus, session.tailOutput)
                    )
                    return
                }

                onPhaseUpdate(.parsing)
                let nodes = Self.parseCSV(at: outputCSVURL, filterZeroDownloadSpeed: shouldFilterZeroSpeed)
                continuation.resume(returning: (nodes, false))
            }
        }
    }

    /// 解析 cfst 產生的 result.csv
    static func parseCSV(at url: URL, filterZeroDownloadSpeed: Bool = true) -> [SpeedTestNode] {
        guard FileManager.default.fileExists(atPath: url.path),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }

        var nodes: [SpeedTestNode] = []
        let lines = content.split(whereSeparator: \.isNewline)

        for (index, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            let columns = line.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

            // 跳過標題列
            if index == 0, let first = columns.first,
               first.contains("IP") || first.contains("地址") {
                continue
            }

            guard columns.count >= 6 else { continue }

            let ip = columns[0]
            let sent = Int(columns[1]) ?? 0
            let received = Int(columns[2]) ?? 0
            let lossRate = parseDouble(columns[3])
            let latencyMs = parseDouble(columns[4])
            let downloadSpeedMBps = parseDouble(columns[5])
            let regionCode = columns.count >= 7 ? columns[6] : ""

            guard !ip.isEmpty else { continue }

            // 啟用下載測速時，過濾掉無效的 0.00 MB/s 節點
            if filterZeroDownloadSpeed && downloadSpeedMBps <= 0.0 {
                continue
            }

            nodes.append(
                SpeedTestNode(
                    ip: ip,
                    sent: sent,
                    received: received,
                    lossRate: lossRate,
                    latencyMs: latencyMs,
                    downloadSpeedMBps: downloadSpeedMBps,
                    regionCode: regionCode
                )
            )
        }

        if filterZeroDownloadSpeed {
            return nodes.sorted {
                if $0.downloadSpeedMBps != $1.downloadSpeedMBps {
                    return $0.downloadSpeedMBps > $1.downloadSpeedMBps
                }
                return $0.latencyMs < $1.latencyMs
            }
        } else {
            return nodes.sorted { $0.latencyMs < $1.latencyMs }
        }
    }

    private static func parseDouble(_ raw: String) -> Double {
        let cleaned = raw.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned) ?? 0.0
    }
}
