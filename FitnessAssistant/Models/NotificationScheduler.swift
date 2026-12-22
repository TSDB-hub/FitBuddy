import SwiftUI
import SwiftData
import UserNotifications

// ============================================================
//  通知提醒
//  规则：每晚一条，只列当天还没记录的项；全部记完则不发
// ============================================================

@MainActor
enum NotificationScheduler {
    static let identifierPrefix = "daily.reminder."

    /// 请求权限（首次开启提醒时调用）
    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            print("[Notify] auth failed:", error)
            return false
        }
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// 重排未来 7 天的提醒
    static func reschedule(context: ModelContext) {
        let repo = Repository(context: context)
        let settings = repo.settings()
        let center = UNUserNotificationCenter.current()

        // 先取消所有旧的
        let ids = (0..<14).map { "\(identifierPrefix)\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)

        guard settings.notifyEnabled else { return }

        let cal = DayKey.calendar
        for offset in 0..<7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: DayKey.normalize(.now)) else { continue }
            let summary = repo.daySummary(on: day)
            // 已全部记完 → 不发
            guard !summary.isComplete else { continue }

            var comps = cal.dateComponents([.year, .month, .day], from: day)
            comps.hour = settings.notifyHour
            comps.minute = settings.notifyMinute

            let content = UNMutableNotificationContent()
            content.title = offset == 0 ? "今天还没记录完" : "别忘了记录"
            content.body = "还差：\(summary.missingItems.joined(separator: "、"))"
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let req = UNNotificationRequest(identifier: "\(identifierPrefix)\(offset)",
                                            content: content, trigger: trigger)
            center.add(req) { err in
                if let err { print("[Notify] add failed:", err) }
            }
        }
    }

}
