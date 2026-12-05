import Foundation

/// 歷史測速紀錄
struct TestHistoryRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var executedAt: Date
    var presetName: String
    var presetSnapshot: TestPreset
    var ipListName: String
    var durationSeconds: Double
    var results: [SpeedTestNode]

    var bestNode: SpeedTestNode? {
        results.first
    }
}
