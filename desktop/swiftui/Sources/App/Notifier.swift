// ============================================================
// 到期提醒：我创建的、我收藏的胶囊到点时发系统通知（应用本地定时，不需要后端）。
// - 登录后同步一次（我创建的 + 我收藏的前两页里未开启的）；封存、收藏时登记，删除、取消收藏时撤销
// - 点通知：回到窗口，进详情并播放开启动画
// ============================================================

import Foundation
import UserNotifications
import AppKit
import HelloTimeKit

@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private(set) var authorized: Bool?

    override init() {
        super.init()
        center.delegate = self
    }

    private var enabled: Bool { UserDefaults.standard.object(forKey: "notifyEnabled") as? Bool ?? true }

    func requestAuthorization() async {
        do {
            authorized = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            authorized = false
            print("[notify] 请求通知权限失败：\(error.localizedDescription)")
        }
        if authorized == false { print("[notify] 未获得通知权限：请到「系统设置 › 通知」允许 HelloTime Pro") }
    }

    private func id(_ capsuleID: String) -> String { "capsule-\(capsuleID)" }

    func schedule(id capsuleID: String, code: String, title: String, openAt: Date) {
        guard enabled, openAt > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = "胶囊开启了"
        content.body = "「\(title)」到了开启时间，点开读一读。"
        content.sound = .default
        content.userInfo = ["code": code]
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: openAt)
        let req = UNNotificationRequest(identifier: id(capsuleID), content: content,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        center.add(req) { _ in }
    }

    func schedule(_ c: CapsuleListItem) { schedule(id: c.id, code: c.code, title: c.title, openAt: c.openAt) }
    func schedule(_ c: CapsuleDetail) { schedule(id: c.id, code: c.code, title: c.title, openAt: c.openAt) }

    func cancel(id capsuleID: String) {
        center.removePendingNotificationRequests(withIdentifiers: [id(capsuleID)])
    }

    func cancelAll() { center.removeAllPendingNotificationRequests() }

    /// 登录后（或重新打开通知开关时）把我创建的、我收藏的未开启胶囊登记一遍
    func sync(api: APIClient) async {
        guard enabled else { return }
        if authorized == nil { await requestAuthorization() }
        guard authorized == true else { return }
        cancelAll()
        for page in 1...2 {
            async let mine = try? api.myCapsules(page: page, pageSize: 20)
            async let favs = try? api.myFavorites(page: page, pageSize: 20)
            for c in ((await mine)?.items ?? []) + ((await favs)?.items ?? []) where !c.isOpened { schedule(c) }
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let code = response.notification.request.content.userInfo["code"] as? String else { return }
        await MainActor.run {
            let m = AppModel.shared
            NSApp.activate()
            if m.viewingCode == code { m.path = [] }
            m.openCapsule(code, play: true)
        }
    }
}
