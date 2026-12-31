// SPDX-License-Identifier: GPL-3.0-only
// Built as a standalone app with a disposable identifier by Tools/test-updates.sh.
import AppKit
import Sparkle

@main
struct UpdateTests {
    @MainActor static func main() throws {
        let id = Bundle.main.bundleIdentifier!
        precondition(id.hasPrefix("io.github.jonsonyuyi.MacLaunchpad.update-test."))
        precondition((Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String)?.hasPrefix("http://127.0.0.1:") == true)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let updates = SoftwareUpdates()
        let menu = NSMenu()
        updates.addItems(to: menu)
        let choices = menu.item(withTitle: L10n.updatePolicy.text)!.submenu!
        let check = menu.item(withTitle: L10n.checkForUpdates.text)!
        let defaults = UserDefaults.standard

        func verify(_ policy: UpdatePolicy) {
            precondition(choices.items.map(\.title) == UpdatePolicy.allCases.map(\.title))
            precondition(choices.items.filter { $0.state == .on }.map(\.tag) == [policy.rawValue])
            precondition(updates.policy == policy)
            precondition(updates.updater.automaticallyChecksForUpdates == (policy != .never))
            precondition(updates.updater.automaticallyDownloadsUpdates == (policy == .automatic))
            precondition(!updates.updater.sendsSystemProfile)
        }
        func select(_ policy: UpdatePolicy) {
            let item = choices.item(withTag: policy.rawValue)!
            precondition(app.sendAction(item.action!, to: item.target, from: item))
            verify(policy)
        }
        func wait(_ seconds: Double, until done: () -> Bool = { false }) {
            let limit = Date(timeIntervalSinceNow: seconds)
            while !done() && Date() < limit {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            }
        }

        let task = CommandLine.arguments[1]
        if task == "select" {
            verify(.notify)
            precondition(updates.updater.updateCheckInterval == 86400)
            select(.automatic)
            select(.notify)
            select(.never)
            print("PASS menu actions, one checkmark, notify by default, no system profile")
            return
        }
        if task == "reset" {
            defaults.removePersistentDomain(forName: id)
            return
        }
        if task == "installed" {
            verify(.automatic)
            print("PASS automatic policy persisted after upgrade")
            return
        }
        // Treat a previously scheduled check as due on this launch.
        defaults.set(Date.distantPast, forKey: "SULastCheckTime")
        if task == "never" || task == "manual" { verify(.never) }
        if task == "notify" { select(.notify) }
        if task == "automatic" { select(.automatic) }
        if task == "reject" { verify(.notify) }
        updates.start()
        if task == "never" {
            wait(3)
            precondition(!updates.hasReminder && !updates.updater.sessionInProgress)
            precondition(check.target != nil && check.action != nil && updates.updater.canCheckForUpdates)
            print("PASS never after restart, manual check available")
        } else if task == "manual" {
            precondition(app.sendAction(check.action!, to: check.target, from: check))
            wait(3)
            verify(.never)
            precondition(NSApp.windows.contains(where: { $0.isVisible }))
            print("PASS manual check while background checks stay disabled")
        } else if task == "notify" {
            wait(12) { updates.hasReminder }
            precondition(updates.hasReminder && !NSApp.windows.contains(where: { $0.isVisible }))
            select(.never)
            updates.showPendingReminder()
            precondition(!NSApp.windows.contains(where: { $0.isVisible }))
            select(.notify)
            updates.showPendingReminder()
            wait(3) { NSApp.windows.contains(where: { $0.isVisible }) }
            precondition(!updates.hasReminder && NSApp.windows.contains(where: { $0.isVisible }))
            print("PASS reminder deferred while hidden, suppressed while disabled, shown on open")
        } else if task == "reject" {
            wait(4)
            precondition(!updates.hasReminder && !updates.updater.sessionInProgress)
            print("PASS invalid feed not presented")
        } else if task == "automatic" {
            wait(15) { updates.updater.lastUpdateCheckDate ?? .distantPast > Date(timeIntervalSinceNow: -60)
                && !updates.updater.sessionInProgress }
            precondition(!updates.hasReminder && !NSApp.windows.contains(where: { $0.isVisible }))
            print("Exiting test bundle to allow installation")
        } else {
            fatalError("Unknown test")
        }
    }
}
