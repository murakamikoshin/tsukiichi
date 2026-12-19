import SwiftUI
import UserNotifications

@main
struct TsukiichiApp: App {
    @StateObject private var store = Store()
    @StateObject private var shop = Purchases()
    @Environment(\.scenePhase) private var phase
    private let notifications = NotificationDelegate()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(shop)
                .tint(Theme.ink)
                .onAppear {
                    notifications.onOpen = { id in Task { @MainActor in store.openAlbumID = id } }
                    UNUserNotificationCenter.current().delegate = notifications
                }
                .onChange(of: phase) { _, new in
                    // 日付が変わっている場合があるので、戻るたびに予約を作り直す
                    if new == .active { store.rescheduleNotifications() }
                }
        }
    }
}
