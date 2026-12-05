import Foundation

/// 單筆測速結果（對應 result.csv 的每一列）
struct SpeedTestNode: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var ip: String
    var sent: Int
    var received: Int
    var lossRate: Double
    var latencyMs: Double
    var downloadSpeedMBps: Double
    var regionCode: String

    init(
        id: UUID = UUID(),
        ip: String,
        sent: Int,
        received: Int,
        lossRate: Double,
        latencyMs: Double,
        downloadSpeedMBps: Double,
        regionCode: String = ""
    ) {
        self.id = id
        self.ip = ip
        self.sent = sent
        self.received = received
        self.lossRate = lossRate
        self.latencyMs = latencyMs
        self.downloadSpeedMBps = downloadSpeedMBps
        self.regionCode = regionCode
    }

    var formattedLatency: String {
        String(format: "%.1f ms", latencyMs)
    }

    var formattedSpeed: String {
        String(format: "%.2f MB/s", downloadSpeedMBps)
    }

    var formattedLossRate: String {
        String(format: "%.0f%%", lossRate * 100)
    }
}
