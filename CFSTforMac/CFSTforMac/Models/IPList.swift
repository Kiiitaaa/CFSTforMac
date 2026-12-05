import Foundation

enum IPVersion: String, Codable, CaseIterable, Sendable {
    case ipv4
    case ipv6

    var displayName: String {
        switch self {
        case .ipv4: return "IPv4"
        case .ipv6: return "IPv6"
        }
    }
}

/// IP 網段清單模型（對應 ip.txt / ipv6.txt 或自訂清單）
struct IPList: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var ipVersion: IPVersion
    var isBuiltIn: Bool
    var content: String
    var updatedAt: Date

    static let builtInIPv4ID = UUID(uuidString: "22222222-2222-2222-2222-222222222201")!
    static let builtInIPv6ID = UUID(uuidString: "22222222-2222-2222-2222-222222222202")!

    /// 計算有效 IP / CIDR 行數
    var entryCount: Int {
        content
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            .count
    }
}
