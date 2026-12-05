import AppKit
import Foundation
import SwiftUI

/// 支援繁體中文與簡體中文即時切換之本地化工具
enum L10n {
    private static let phraseReplacements: [(String, String)] = [
        ("跟隨系統 (System)", "跟随系统 (System)"),
        ("登入時啟動", "登录时启动"),
        ("介面語言", "界面语言"),
        ("外觀模式", "外观模式"),
        ("跟隨系統", "跟随系统"),
        ("淺色（白天）", "浅色（白天）"),
        ("深色（黑夜）", "深色（黑夜）"),
        ("併發執行緒", "并发线程"),
        ("歷史紀錄", "历史记录"),
        ("測速紀錄", "测速记录"),
        ("核心與設定", "核心与设置"),
        ("詳細設定", "详细设置"),
        ("封包保底版", "内置保底版"),
        ("封包內建保底版", "内置保底版"),
        ("官方預設", "官方默认"),
        ("預設 IPv4", "默认 IPv4"),
        ("預設測速地址", "默认测速地址"),
        ("預設地址", "默认地址"),
        ("預設為 TCPing", "默认为 TCPing"),
        ("預設 200", "默认 200"),
        ("預設 4 次", "默认 4 次"),
        ("預設 443", "默认 443"),
        ("使用預設", "使用默认"),
        ("串流影音", "流媒体影音"),
        ("主視窗", "主窗口"),
        ("選單列", "菜单栏"),
        ("剪貼簿", "剪贴板"),
        ("執行檔", "可执行文件"),
        ("紀錄", "记录"),
        ("設定", "设置"),
        ("視窗", "窗口"),
        ("內建", "内置"),
        ("自訂", "自定义"),
        ("檔案", "文件"),
        ("資訊", "信息"),
        ("檢視", "查看"),
        ("網路", "网络")
    ]

    static func t(_ text: String, language: AppLanguage) -> String {
        guard language.resolvedIsSimplified else { return text }

        var result = text
        for (hant, hans) in phraseReplacements where result.contains(hant) {
            result = result.replacingOccurrences(of: hant, with: hans)
        }
        return result.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? result
    }
}

extension Color {
    /// 依據淺色／深色外觀自動切換的高對比翠綠色
    static var cfstEmerald: Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(red: 0.22, green: 0.82, blue: 0.48, alpha: 1.0)
                    : NSColor(red: 0.08, green: 0.62, blue: 0.34, alpha: 1.0)
            }
        )
    }
}
