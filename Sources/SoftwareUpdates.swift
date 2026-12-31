// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Sparkle

enum UpdatePolicy: Int, CaseIterable {
    case never, notify, automatic

    var title: String {
        switch self {
        case .never: return L10n.updateNever.text
        case .notify: return L10n.updateNotify.text
        case .automatic: return L10n.updateAutomatic.text
        }
    }
}

@MainActor
final class SoftwareUpdates: NSObject, SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate, NSMenuDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
    var updater: SPUUpdater { controller.updater }
    private(set) var hasReminder = false

    // Sparkle 自己保存这两个偏好。首次启动使用 Info.plist 的默认值，后续不覆盖用户选择。
    var policy: UpdatePolicy {
        get {
            guard updater.automaticallyChecksForUpdates else { return .never }
            return updater.automaticallyDownloadsUpdates ? .automatic : .notify
        }
        set {
            if newValue != .automatic { updater.automaticallyDownloadsUpdates = false }
            updater.automaticallyChecksForUpdates = newValue != .never
            if newValue == .automatic { updater.automaticallyDownloadsUpdates = true }
        }
    }

    func start() {
        controller.startUpdater()
    }

    func addItems(to menu: NSMenu) {
        let check = menu.addItem(withTitle: L10n.checkForUpdates.text,
                                 action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
        check.target = controller
        let parent = menu.addItem(withTitle: L10n.updatePolicy.text, action: nil, keyEquivalent: "")
        let choices = NSMenu(title: parent.title)
        choices.delegate = self
        for mode in UpdatePolicy.allCases {
            let item = choices.addItem(withTitle: mode.title, action: #selector(selectPolicy(_:)), keyEquivalent: "")
            item.tag = mode.rawValue
            item.target = self
            if mode == .automatic { item.toolTip = L10n.updateOnQuit.text }
        }
        menuNeedsUpdate(choices)
        parent.submenu = choices
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let selected = policy.rawValue
        for item in menu.items { item.state = item.tag == selected ? .on : .off }
    }

    @objc private func selectPolicy(_ item: NSMenuItem) {
        guard let choice = UpdatePolicy(rawValue: item.tag), choice != policy else { return }
        policy = choice
        if let menu = item.menu { menuNeedsUpdate(menu) }
    }

    // 关闭时拦住刚排入队列的检查和仍在等待服务器回复的检查。用户手动点击不受影响。
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if updateCheck == .updatesInBackground && policy == .never { throw CancellationError() }
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate update: SUAppcastItem,
                 updateCheck: SPUUpdateCheck) throws {
        try self.updater(updater, mayPerform: updateCheck)
    }

    // 后台发现更新时不抢前台。由启动台下次显示时唤起 Sparkle 已经准备好的对话框。
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                              andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        hasReminder = !handleShowingUpdate
    }

    func showPendingReminder() {
        guard hasReminder, policy != .never, updater.canCheckForUpdates else { return }
        hasReminder = false
        updater.checkForUpdates()
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        hasReminder = false
    }

    func standardUserDriverWillFinishUpdateSession() {
        hasReminder = false
    }
}
