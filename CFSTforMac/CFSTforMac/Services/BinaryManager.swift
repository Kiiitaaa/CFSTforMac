import Foundation

enum CoreSource: String, Sendable {
    case updated
    case bundled

    var displayName: String {
        switch self {
        case .updated: return "更新版核心"
        case .bundled: return "封包保底版"
        }
    }
}

struct CoreInfo: Sendable, Equatable {
    let url: URL
    let version: String
    let source: CoreSource
}

struct CoreReleaseInfo: Sendable, Equatable {
    let version: String
    let assetName: String
    let downloadURL: URL
    let assetSize: Int64
    let releasePageURL: URL
}

enum BinaryManagerError: LocalizedError, Sendable {
    case executableNotFound
    case invalidResponse
    case noCompatibleAsset(String)
    case downloadFailed(String)
    case extractionFailed(String)
    case healthCheckFailed

    var errorDescription: String? {
        switch self {
        case .executableNotFound:
            return "找不到可用的 cfst 核心執行檔，請確認 BundledCore 資源是否完整。"
        case .invalidResponse:
            return "無法解析 GitHub 釋出資訊，請稍後再試。"
        case .noCompatibleAsset(let arch):
            return "最新釋出版本中找不到適用於 macOS (\(arch)) 的壓縮檔。"
        case .downloadFailed(let detail):
            return "下載更新檔失敗：\(detail)"
        case .extractionFailed(let detail):
            return "解壓縮更新檔失敗：\(detail)"
        case .healthCheckFailed:
            return "新版核心未通過啟動檢查，已自動保留現有可用版本。"
        }
    }
}

/// 管理 CloudflareST (cfst) 執行檔的定位、保底回退、版本偵測與線上更新
final class BinaryManager: Sendable {
    static let shared = BinaryManager()

    private let candidateBinaryNames = ["cfst", "CloudflareST"]
    private let latestReleaseAPI = URL(string: "https://api.github.com/repos/XIU2/CloudflareSpeedTest/releases/latest")!
    private let minValidBinarySizeBytes: Int64 = 100_000

    /// 根據偏好設定解析目前可用的核心執行檔（含大小與可執行權限健檢，損毀時自動回退保底版）
    func resolveExecutable(
        preference: CoreSourcePreference,
        binDirectory: URL? = nil
    ) throws -> (url: URL, source: CoreSource) {
        let fm = FileManager.default
        let resolvedBinDir = binDirectory ?? StorageService.shared.binDirectory

        if preference == .autoPreferUpdated {
            for name in candidateBinaryNames {
                let candidate = resolvedBinDir.appendingPathComponent(name)
                if isValidExecutable(at: candidate) {
                    return (candidate, .updated)
                }
            }
        }

        if let bundledURL = bundledExecutableURL() {
            ensureExecutablePermission(at: bundledURL)
            if fm.isExecutableFile(atPath: bundledURL.path) {
                return (bundledURL, .bundled)
            }
        }

        throw BinaryManagerError.executableNotFound
    }

    func isValidExecutable(at url: URL) -> Bool {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: url.path) else { return false }
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return false
        }
        return size.int64Value >= minValidBinarySizeBytes
    }

    func bundledCoreDirectory() -> URL? {
        Bundle.main.url(forResource: "BundledCore", withExtension: nil)
    }

    func bundledExecutableURL() -> URL? {
        guard let dir = bundledCoreDirectory() else { return nil }
        let fm = FileManager.default
        for name in candidateBinaryNames {
            let url = dir.appendingPathComponent(name)
            if fm.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    func ensureExecutablePermission(at url: URL) {
        let fm = FileManager.default
        guard !fm.isExecutableFile(atPath: url.path) else { return }
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    /// 偵測指定執行檔的當前狀態與版本
    func inspectCore(preference: CoreSourcePreference, binDirectory: URL? = nil) async throws -> CoreInfo {
        let resolved = try resolveExecutable(preference: preference, binDirectory: binDirectory)
        let version = await detectVersion(at: resolved.url)
        return CoreInfo(url: resolved.url, version: version, source: resolved.source)
    }

    /// 透過 `cfst -v` 擷取版本號（第一行解析完成即中止等待，避免離線時卡在檢查更新）
    func detectVersion(at executableURL: URL) async -> String {
        (await detectVersionStrict(at: executableURL)) ?? "v2.3.5"
    }

    /// 嚴格執行 `<binary> -v` 並解析實際版本號，無法執行或無版本號時回傳 nil
    func detectVersionStrict(at executableURL: URL) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = executableURL
                process.arguments = ["-v"]

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = pipe
                process.standardInput = FileHandle.nullDevice

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                // 最多等待 1.8 秒，因為 cfst -v 首行輸出後還會嘗試聯網檢查更新
                let deadline = Date().addingTimeInterval(1.8)
                while process.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }
                if process.isRunning {
                    process.terminate()
                }

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8) ?? ""
                continuation.resume(returning: Self.parseStrictVersionString(from: output))
            }
        }
    }

    // MARK: - 線上檢查與安裝更新

    func checkLatestRelease() async throws -> CoreReleaseInfo {
        var request = URLRequest(url: latestReleaseAPI)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("CFSTforMac", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw BinaryManagerError.invalidResponse
        }

        let decoded = try JSONDecoder().decode(GitHubReleaseResponse.self, from: data)
        let normalizedTag = decoded.tagName.hasPrefix("v") ? decoded.tagName : "v\(decoded.tagName)"
        let releasePage = URL(string: decoded.htmlURL)
            ?? URL(string: "https://github.com/XIU2/CloudflareSpeedTest/releases")!

        #if arch(arm64)
        let archKeyword = "darwin_arm64"
        let archLabel = "arm64"
        #else
        let archKeyword = "darwin_amd64"
        let archLabel = "amd64"
        #endif

        guard let asset = decoded.assets.first(where: { item in
            let lower = item.name.lowercased()
            return lower.contains(archKeyword)
                && !lower.contains("_old")
                && (lower.hasSuffix(".zip") || lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tgz"))
        }), let downloadURL = URL(string: asset.browserDownloadURL) else {
            throw BinaryManagerError.noCompatibleAsset(archLabel)
        }

        return CoreReleaseInfo(
            version: normalizedTag,
            assetName: asset.name,
            downloadURL: downloadURL,
            assetSize: asset.size,
            releasePageURL: releasePage
        )
    }

    func downloadAndInstallUpdate(
        from release: CoreReleaseInfo,
        into targetBinDirectory: URL? = nil
    ) async throws -> CoreInfo {
        let fm = FileManager.default
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("cfst-update-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer {
            try? fm.removeItem(at: stagingDir)
        }

        var request = URLRequest(url: release.downloadURL)
        request.timeoutInterval = 120
        request.setValue("CFSTforMac", forHTTPHeaderField: "User-Agent")

        let archiveURL = stagingDir.appendingPathComponent(release.assetName)
        do {
            let (downloadedTempURL, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw BinaryManagerError.downloadFailed("伺服器回應狀態異常")
            }
            try fm.moveItem(at: downloadedTempURL, to: archiveURL)
        } catch let err as BinaryManagerError {
            throw err
        } catch {
            throw BinaryManagerError.downloadFailed(error.localizedDescription)
        }

        let extractDir = stagingDir.appendingPathComponent("extracted", isDirectory: true)
        try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
        try await extractArchive(at: archiveURL, into: extractDir)

        guard let extractedBinary = findBinaryRecursively(in: extractDir) else {
            throw BinaryManagerError.extractionFailed("壓縮檔內找不到 cfst 執行檔")
        }

        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: extractedBinary.path)
        guard isValidExecutable(at: extractedBinary),
              let verifiedVersion = await detectVersionStrict(at: extractedBinary) else {
            throw BinaryManagerError.healthCheckFailed
        }

        let binDir = targetBinDirectory ?? StorageService.shared.binDirectory
        if !fm.fileExists(atPath: binDir.path) {
            try fm.createDirectory(at: binDir, withIntermediateDirectories: true)
        }

        for name in candidateBinaryNames {
            let old = binDir.appendingPathComponent(name)
            if fm.fileExists(atPath: old.path) {
                try? fm.removeItem(at: old)
            }
        }

        let destination = binDir.appendingPathComponent("cfst")
        try fm.moveItem(at: extractedBinary, to: destination)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)

        return CoreInfo(url: destination, version: verifiedVersion, source: .updated)
    }

    func removeUpdatedBinary(in targetBinDirectory: URL? = nil) throws {
        let fm = FileManager.default
        let binDir = targetBinDirectory ?? StorageService.shared.binDirectory
        for name in candidateBinaryNames {
            let candidate = binDir.appendingPathComponent(name)
            if fm.fileExists(atPath: candidate.path) {
                try fm.removeItem(at: candidate)
            }
        }
    }

    static func isVersion(_ remote: String, newerThan local: String) -> Bool {
        let rParts = numericSegments(from: remote)
        let lParts = numericSegments(from: local)
        guard !rParts.isEmpty, !lParts.isEmpty else { return false }

        let count = max(rParts.count, lParts.count)
        for i in 0..<count {
            let r = i < rParts.count ? rParts[i] : 0
            let l = i < lParts.count ? lParts[i] : 0
            if r != l {
                return r > l
            }
        }
        return false
    }

    // MARK: - Helpers

    private func extractArchive(at archiveURL: URL, into destinationDir: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let lower = archiveURL.lastPathComponent.lowercased()
                let process = Process()
                if lower.hasSuffix(".zip") {
                    // ditto 可安全處理含非 UTF-8 檔名的 zip，不會像 unzip 卡在互動提示
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                    process.arguments = ["-xk", archiveURL.path, destinationDir.path]
                } else {
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
                    process.arguments = ["-xzf", archiveURL.path, "-C", destinationDir.path]
                }
                let errPipe = Pipe()
                process.standardError = errPipe
                process.standardOutput = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice

                do {
                    try process.run()
                    process.waitUntilExit()
                } catch {
                    continuation.resume(throwing: BinaryManagerError.extractionFailed(error.localizedDescription))
                    return
                }

                if process.terminationStatus == 0 {
                    continuation.resume(returning: ())
                } else {
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let errText = String(data: errData, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    continuation.resume(
                        throwing: BinaryManagerError.extractionFailed(
                            errText.isEmpty ? "退出碼 \(process.terminationStatus)" : errText
                        )
                    )
                }
            }
        }
    }

    private func findBinaryRecursively(in root: URL) -> URL? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        for case let fileURL as URL in enumerator {
            if candidateBinaryNames.contains(fileURL.lastPathComponent) {
                return fileURL
            }
        }
        return nil
    }

    private static func numericSegments(from version: String) -> [Int] {
        let cleaned = version.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "v", with: "", options: [.anchored, .caseInsensitive])
        return cleaned.split(separator: ".").compactMap { Int($0) }
    }

    private static func parseStrictVersionString(from output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.range(of: #"^v?\d+\.\d+\.\d+"#, options: .regularExpression) != nil {
                return trimmed.hasPrefix("v") ? trimmed : "v\(trimmed)"
            }
        }
        return nil
    }
}

private struct GitHubReleaseResponse: Decodable {
    let tagName: String
    let htmlURL: String
    let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case assets
    }
}

private struct GitHubReleaseAsset: Decodable {
    let name: String
    let size: Int64
    let browserDownloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case size
        case browserDownloadURL = "browser_download_url"
    }
}
