import Foundation
import UserNotifications

/// 記念日の朝に出す通知。端末の中で予約するだけで、サーバーは使わない。
enum Notifier {
    /// iOS が1つのアプリに許す予約は64件まで。余裕を持たせる
    private static let limit = 60
    private static let perAlbum = 12

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// 予約を全部作り直す。近い日から順に limit 件まで
    static func reschedule(albums: [Album], hour: Int) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let now = Date()
        var items: [(date: Date, album: Album, k: Int)] = []
        for al in albums {
            var k = al.pastSlots().count
            // 今日が撮る日でまだ撮っていなければ、今日の分も候補に入れる
            if let due = al.dueSlot() { k = due.k }
            var added = 0
            while added < perAlbum {
                let day = al.slotDate(k)
                if let fire = Cal.cal.date(bySettingHour: hour, minute: 0, second: 0, of: day), fire > now, al.shots[k] == nil {
                    items.append((fire, al, k))
                    added += 1
                }
                k += 1
                if k > 2400 { break }
            }
        }
        items.sort { $0.date < $1.date }
        for it in items.prefix(limit) {
            let content = UNMutableNotificationContent()
            content.title = "今日は\(it.album.name)の\(it.album.slotLabel(it.k))"
            content.body = "前回と同じ構図で、1枚撮りましょう。"
            content.sound = .default
            content.userInfo = ["album": it.album.id]
            let comps = Cal.cal.dateComponents([.year, .month, .day, .hour, .minute], from: it.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: "\(it.album.id)_\(it.k)", content: content, trigger: trigger))
        }
    }
}

/// 通知をタップしたら、そのアルバムを開く。アプリを開いている間に来た通知もバナーで出す
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    var onOpen: ((String) -> Void)?

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let id = response.notification.request.content.userInfo["album"] as? String {
            DispatchQueue.main.async { self.onOpen?(id) }
        }
        completionHandler()
    }
}
