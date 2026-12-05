import Foundation
import UserNotifications

/// 處理 macOS 本地測速完成通知
@MainActor
final class NotificationService {
    static let shared = NotificationService()

    private var hasRequestedPermission = false

    private var canUseNotifications: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    func requestAuthorizationIfNeeded() {
        guard canUseNotifications, !hasRequestedPermission else { return }
        hasRequestedPermission = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func sendTestCompletedNotification(
        presetName: String,
        results: [SpeedTestNode],
        language: AppLanguage = .system
    ) {
        guard canUseNotifications else { return }

        let content = UNMutableNotificationContent()
        content.title = L10n.t("CFSTforMac · \(presetName) 測速完成", language: language)

        if let best = results.first {
            if best.downloadSpeedMBps > 0 {
                content.body = L10n.t(
                    "最優節點 \(best.ip) · 延遲 \(best.formattedLatency) · 速度 \(best.formattedSpeed)",
                    language: language
                )
            } else {
                content.body = L10n.t(
                    "最優節點 \(best.ip) · 延遲 \(best.formattedLatency) · 丟包 \(best.formattedLossRate)",
                    language: language
                )
            }
        } else {
            content.body = L10n.t("測速已結束，但沒有符合篩選門檻的節點。", language: language)
        }
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "cfst-completed-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
