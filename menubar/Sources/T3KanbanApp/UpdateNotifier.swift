import AppKit
import KanbanCore
@preconcurrency import UserNotifications

/// One system notification per new build. Does nothing outside an .app bundle
/// (UNUserNotificationCenter crashes under `swift run`).
@MainActor
final class UpdateNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let notifiedKey = "updateNotifiedBuild"

    var onClick: () -> Void = {}
    private let defaults = UserDefaults.standard
    private let inBundle = Bundle.main.bundleURL.pathExtension == "app"

    override init() {
        super.init()
        if inBundle { UNUserNotificationCenter.current().delegate = self }
    }

    /// The build is stored once we have tried to notify for it, also when the user denied
    /// notifications, so we neither ask nor retry for the same build.
    func notifyIfNeeded(_ release: ReleaseInfo, kind: InstallKind, isDevBuild: Bool) {
        guard inBundle else { return }
        let last = defaults.object(forKey: Self.notifiedKey) as? Int
        guard UpdatePolicy.shouldNotify(remoteBuild: release.build, lastNotified: last, isDevBuild: isDevBuild) else { return }
        defaults.set(release.build, forKey: Self.notifiedKey)
        let text = UpdatePolicy.notification(for: release, kind: kind)
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            let request = UNNotificationRequest(identifier: "update-\(release.build)", content: content, trigger: nil)
            center.add(request) { _ in }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in self.onClick() }
        completionHandler()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }
}
