import Foundation

struct OfficialIPUpdateResult: Sendable, Equatable {
    let ipv4Content: String
    let ipv6Content: String
    let ipv4Count: Int
    let ipv6Count: Int
    let sourceName: String
}

enum IPListManagerError: LocalizedError, Sendable {
    case emptyIPList
    case networkFailed(String)
    case invalidCIDRContent(String)

    var errorDescription: String? {
        switch self {
        case .emptyIPList:
            return "選定的 IP 清單沒有任何有效的 IP 或網段。"
        case .networkFailed(let detail):
            return "無法取得線上 IP 清單：\(detail)"
        case .invalidCIDRContent(let detail):
            return "下載的 IP 清單格式無效（\(detail)），已保留原有清單。"
        }
    }
}

/// 管理內建與自訂 IP 清單
final class IPListManager: Sendable {
    static let shared = IPListManager()

    private let primaryIPv4URL = URL(string: "https://raw.githubusercontent.com/XIU2/CloudflareSpeedTest/master/ip.txt")!
    private let primaryIPv6URL = URL(string: "https://raw.githubusercontent.com/XIU2/CloudflareSpeedTest/master/ipv6.txt")!
    private let fallbackIPv4URL = URL(string: "https://www.cloudflare.com/ips-v4")!
    private let fallbackIPv6URL = URL(string: "https://www.cloudflare.com/ips-v6")!

    /// 首次啟動時從 BundledCore 讀取預設 IPv4 / IPv6 清單
    func seedBuiltInLists() -> [IPList] {
        let bundledDir = BinaryManager.shared.bundledCoreDirectory()

        let ipv4Content = readBundledText(named: "ip", directory: bundledDir)
            ?? "104.16.0.0/13\n104.24.0.0/14\n172.64.0.0/13\n162.158.0.0/15\n"
        let ipv6Content = readBundledText(named: "ipv6", directory: bundledDir)
            ?? "2606:4700::/32\n2400:cb00::/32\n"

        return [
            IPList(
                id: IPList.builtInIPv4ID,
                name: "官方預設 IPv4 (ip.txt)",
                ipVersion: .ipv4,
                isBuiltIn: true,
                content: ipv4Content,
                updatedAt: Date()
            ),
            IPList(
                id: IPList.builtInIPv6ID,
                name: "官方預設 IPv6 (ipv6.txt)",
                ipVersion: .ipv6,
                isBuiltIn: true,
                content: ipv6Content,
                updatedAt: Date()
            )
        ]
    }

    /// 線上更新官方 IPv4 / IPv6 網段清單（優先 XIU2 上游，失敗自動改抓 Cloudflare 官方端點）
    func fetchOfficialIPLists() async throws -> OfficialIPUpdateResult {
        if let primary = try? await fetchPair(
            ipv4URL: primaryIPv4URL,
            ipv6URL: primaryIPv6URL,
            sourceName: "XIU2/CloudflareSpeedTest 上游"
        ) {
            return primary
        }

        return try await fetchPair(
            ipv4URL: fallbackIPv4URL,
            ipv6URL: fallbackIPv6URL,
            sourceName: "Cloudflare 官方"
        )
    }

    /// 驗證並標準化下載的 CIDR 內容，過濾 HTML 或無效文字
    static func validateAndNormalizeCIDRs(
        _ raw: String,
        version: IPVersion
    ) -> (content: String, count: Int)? {
        let lines = raw.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }

        guard !lines.isEmpty else { return nil }

        let pattern: String = switch version {
        case .ipv4:
            #"^\d{1,3}(\.\d{1,3}){3}(/\d{1,2})?$"#
        case .ipv6:
            #"^[0-9a-fA-F:]+(/\d{1,3})?$"#
        }

        let validLines = lines.filter { line in
            line.range(of: pattern, options: .regularExpression) != nil
        }

        let minExpectedCount = version == .ipv4 ? 5 : 2
        guard validLines.count >= minExpectedCount,
              validLines.count == lines.count else {
            return nil
        }

        let normalized = validLines.joined(separator: "\n") + "\n"
        return (normalized, validLines.count)
    }

    /// 將清單寫入單次測速用的暫存檔案
    func writeTempIPFile(for ipList: IPList, inside directory: URL) throws -> URL {
        guard ipList.entryCount > 0 else {
            throw IPListManagerError.emptyIPList
        }
        let targetURL = directory.appendingPathComponent("ip_input.txt")
        try ipList.content.write(to: targetURL, atomically: true, encoding: .utf8)
        return targetURL
    }

    // MARK: - Helpers

    private func fetchPair(
        ipv4URL: URL,
        ipv6URL: URL,
        sourceName: String
    ) async throws -> OfficialIPUpdateResult {
        async let v4Raw = downloadText(from: ipv4URL)
        async let v6Raw = downloadText(from: ipv6URL)
        let (raw4, raw6) = try await (v4Raw, v6Raw)

        guard let parsed4 = Self.validateAndNormalizeCIDRs(raw4, version: .ipv4) else {
            throw IPListManagerError.invalidCIDRContent("IPv4 格式驗證失敗")
        }
        guard let parsed6 = Self.validateAndNormalizeCIDRs(raw6, version: .ipv6) else {
            throw IPListManagerError.invalidCIDRContent("IPv6 格式驗證失敗")
        }

        return OfficialIPUpdateResult(
            ipv4Content: parsed4.content,
            ipv6Content: parsed6.content,
            ipv4Count: parsed4.count,
            ipv6Count: parsed6.count,
            sourceName: sourceName
        )
    }

    private func downloadText(from url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("CFSTforMac", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw IPListManagerError.networkFailed(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw IPListManagerError.networkFailed("HTTP 狀態異常")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw IPListManagerError.invalidCIDRContent("無法以 UTF-8 解碼")
        }
        return text
    }

    private func readBundledText(named fileName: String, directory: URL?) -> String? {
        if let dir = directory {
            let url = dir.appendingPathComponent("\(fileName).txt")
            if let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty {
                return text
            }
        }
        if let directURL = Bundle.main.url(forResource: fileName, withExtension: "txt"),
           let text = try? String(contentsOf: directURL, encoding: .utf8),
           !text.isEmpty {
            return text
        }
        return nil
    }
}
