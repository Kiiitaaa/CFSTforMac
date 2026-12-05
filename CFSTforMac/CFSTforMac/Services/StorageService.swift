import Foundation

/// 負責將應用資料以 JSON 格式持久化至 Application Support
final class StorageService: Sendable {
    static let shared = StorageService()

    private let appFolderName = "CFSTforMac"

    var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent(appFolderName, isDirectory: true)
    }

    var binDirectory: URL {
        appSupportDirectory.appendingPathComponent("bin", isDirectory: true)
    }

    private var presetsFileURL: URL {
        appSupportDirectory.appendingPathComponent("presets.json")
    }

    private var ipListsFileURL: URL {
        appSupportDirectory.appendingPathComponent("ip_lists.json")
    }

    private var historyFileURL: URL {
        appSupportDirectory.appendingPathComponent("history.json")
    }

    private var settingsFileURL: URL {
        appSupportDirectory.appendingPathComponent("settings.json")
    }

    func ensureDirectoriesExist() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: appSupportDirectory.path) {
            try fm.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        }
        if !fm.fileExists(atPath: binDirectory.path) {
            try fm.createDirectory(at: binDirectory, withIntermediateDirectories: true)
        }
    }

    // MARK: - Presets

    func loadPresets() -> [TestPreset]? {
        loadJSON([TestPreset].self, from: presetsFileURL)
    }

    func savePresets(_ presets: [TestPreset]) {
        saveJSON(presets, to: presetsFileURL)
    }

    // MARK: - IP Lists

    func loadIPLists() -> [IPList]? {
        loadJSON([IPList].self, from: ipListsFileURL)
    }

    func saveIPLists(_ lists: [IPList]) {
        saveJSON(lists, to: ipListsFileURL)
    }

    // MARK: - History

    func loadHistory() -> [TestHistoryRecord]? {
        loadJSON([TestHistoryRecord].self, from: historyFileURL)
    }

    func saveHistory(_ records: [TestHistoryRecord]) {
        saveJSON(records, to: historyFileURL)
    }

    // MARK: - Settings

    func loadSettings() -> AppSettings? {
        loadJSON(AppSettings.self, from: settingsFileURL)
    }

    func saveSettings(_ settings: AppSettings) {
        saveJSON(settings, to: settingsFileURL)
    }

    // MARK: - Generic JSON Helpers

    private func loadJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(T.self, from: data)
        } catch {
            return nil
        }
    }

    private func saveJSON<T: Encodable>(_ value: T, to url: URL) {
        do {
            try ensureDirectoriesExist()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(value)
            try data.write(to: url, options: .atomic)
        } catch {
            // Ignore write errors silently in MVP; could surface diagnostics later
        }
    }
}
