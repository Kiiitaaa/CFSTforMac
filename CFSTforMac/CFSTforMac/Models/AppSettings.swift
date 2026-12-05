import AppKit
import Foundation
import SwiftUI

enum CoreSourcePreference: String, Codable, CaseIterable, Sendable {
    case autoPreferUpdated
    case bundledOnly

    var displayName: String {
        switch self {
        case .autoPreferUpdated:
            return "優先使用更新版（異常自動回退保底版）"
        case .bundledOnly:
            return "僅使用封包內建保底版"
        }
    }
}

enum AppAppearance: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark

    var displayName: String {
        switch self {
        case .system: return "跟隨系統"
        case .light: return "淺色（白天）"
        case .dark: return "深色（黑夜）"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system
    case traditionalChinese
    case simplifiedChinese

    var displayName: String {
        switch self {
        case .system: return "跟隨系統 (System)"
        case .traditionalChinese: return "繁體中文"
        case .simplifiedChinese: return "簡體中文"
        }
    }

    var resolvedIsSimplified: Bool {
        switch self {
        case .simplifiedChinese:
            return true
        case .traditionalChinese:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first ?? ""
            return preferred.contains("Hans") || preferred.hasPrefix("zh-CN") || preferred.hasPrefix("zh-SG")
        }
    }

    var resolvedLocale: Locale {
        Locale(identifier: resolvedIsSimplified ? "zh-Hans" : "zh-Hant")
    }
}

/// 應用程式偏好設定
struct AppSettings: Codable, Hashable, Sendable {
    var enableNotifications: Bool = true
    var defaultCopyCount: Int = 3
    var coreSourcePreference: CoreSourcePreference = .autoPreferUpdated
    var appearance: AppAppearance = .system
    var language: AppLanguage = .system

    init(
        enableNotifications: Bool = true,
        defaultCopyCount: Int = 3,
        coreSourcePreference: CoreSourcePreference = .autoPreferUpdated,
        appearance: AppAppearance = .system,
        language: AppLanguage = .system
    ) {
        self.enableNotifications = enableNotifications
        self.defaultCopyCount = defaultCopyCount
        self.coreSourcePreference = coreSourcePreference
        self.appearance = appearance
        self.language = language
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enableNotifications = try container.decodeIfPresent(Bool.self, forKey: .enableNotifications) ?? true
        defaultCopyCount = try container.decodeIfPresent(Int.self, forKey: .defaultCopyCount) ?? 3
        coreSourcePreference = try container.decodeIfPresent(CoreSourcePreference.self, forKey: .coreSourcePreference) ?? .autoPreferUpdated
        appearance = try container.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
    }
}
