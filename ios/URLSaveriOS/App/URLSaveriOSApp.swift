import SwiftUI
import UIKit
import UserNotifications

extension Notification.Name {
    static let openSharedTagCloudFromNotification = Notification.Name("openSharedTagCloudFromNotification")
}

final class URLSaverNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.content.userInfo["route"] as? String == "shared-tag-cloud" else {
            return
        }
        if let remoteTagID = response.notification.request.content.userInfo["remoteTagID"] as? String,
           !remoteTagID.isEmpty {
            UserDefaults.standard.set(remoteTagID, forKey: "pendingSharedTagRemoteIDFromNotification")
        }
        UserDefaults.standard.set(true, forKey: "pendingOpenSharedTagCloudFromNotification")
        await MainActor.run {
            NotificationCenter.default.post(name: .openSharedTagCloudFromNotification, object: nil)
        }
    }
}

@main
struct URLSaveriOSApp: App {
    @UIApplicationDelegateAdaptor(URLSaverNotificationDelegate.self) private var notificationDelegate
    @StateObject private var model: URLSaverAppModel
    @AppStorage(HomeBackgroundPreferenceStore.key) private var colorRaw = HomeBackgroundStyle.defaultStyle.rawValue
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // 項目D: 未捕獲例外（NSException）を端末内ログに残す。自動送信はしない。
        CrashLogStore.installUncaughtExceptionHandler()
        let databaseURL = SharedContainer.databaseURL()
        FirstRunOnboardingStore.initialize(
            hadExistingDatabaseBeforeStartup: FileManager.default.fileExists(atPath: databaseURL.path)
        )
        let services = AppServices.shared
        _model = StateObject(wrappedValue: URLSaverAppModel(services: services))
        AppBackgroundScheduler.register(services: services)
    }

    var body: some Scene {
        WindowGroup {
            GeometryReader { proxy in
                Group {
                    #if DEBUG
                    if SharedTagCloudSheet.isVisualFixtureEnabled {
                        SharedTagCloudSheet(model: model).visualFixture
                    } else {
                        RootView(model: model)
                    }
                    #else
                    RootView(model: model)
                    #endif
                }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                    .background(LinearGradient(
                        colors: AppDisplayColorPalette.colors(for: HomeBackgroundPreferenceStore.resolve(rawValue: colorRaw)),
                        startPoint: .top,
                        endPoint: .bottom
                    ).ignoresSafeArea())
                    .preferredColorScheme(AppDisplayColorPalette.colorScheme)
                    .task {
                        #if DEBUG
                        guard !SharedTagCloudSheet.isVisualFixtureEnabled else { return }
                        #endif
                        await model.bootstrapIfNeeded()
                    }
                    .onOpenURL { url in
                        #if DEBUG
                        guard !SharedTagCloudSheet.isVisualFixtureEnabled else { return }
                        #endif
                        Task {
                            await model.handleIncomingURL(url)
                        }
                    }
                    .onChange(of: scenePhase) { _, newPhase in
                        guard newPhase == .active else { return }
                        #if DEBUG
                        guard !SharedTagCloudSheet.isVisualFixtureEnabled else { return }
                        #endif
                        Task {
                            await model.refreshAfterReturningToForeground()
                        }
                    }
            }
        }
    }
}
