// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// Invoked only by the offscreen gallery. Verify real menu actions and state preservation.
@MainActor func checkLanguageUI(_ board: Board) {
    precondition(Bundle.main.bundleIdentifier == "io.github.jonsonyuyi.MacLaunchpad.gallery")
    let delegate = Delegate()
    delegate.board = board
    NSApp.delegate = delegate
    defer { NSApp.delegate = nil }
    delegate.installMenu()
    let original = board.model
    let system = AppLanguage.system.resolved
    func choose(_ language: AppLanguage) {
        let menu = board.languageMenu().submenu!
        let item = menu.items.first { $0.representedObject as? String == language.rawValue }!
        precondition(NSApp.sendAction(item.action!, to: item.target, from: item))
        precondition(AppLanguage.current == language)
        precondition(board.languageMenu().submenu!.item(withTitle: language.title)?.state == .on)
    }
    func check(_ language: AppLanguage) {
        let en = language == .english
        let menu = board.layoutMenu()
        let installed = NSApp.mainMenu?.items.first { $0.identifier == Board.layoutMenuID }?.submenu
        precondition(installed?.title == (en ? "Layout" : "布局"))
        precondition(menu.item(withTitle: en ? "Export Layout…" : "导出布局…") != nil)
        precondition(menu.item(withTitle: en ? "Import Layout…" : "导入布局…") != nil)
        let gestures = menu.item(withTitle: en ? "Four-Finger Gestures" : "四指手势")?.submenu
        precondition(gestures?.item(withTitle: L10n.externalTrackpad.text) != nil)
        let policies = menu.item(withTitle: en ? "Update Policy" : "更新策略")!.submenu!
        precondition(policies.items.map(\.title) == (en ?
            ["Never Check", "Automatically Check and Notify", "Automatically Check and Install"] :
            ["永不检查", "自动检查并提示", "自动检查并自动更新"]))
        precondition(policies.items.map(\.state) == [.off, .on, .off])
        precondition(menu.item(withTitle: en ? "Check for Updates…" : "检查更新…")?.action != nil)
        precondition(gestures?.items[1].title == (en ? "Pinch to Open, Keep Show Desktop" : "捏合打开，保留显示桌面"))
        precondition(board.iconMenu(for: "0").item(withTitle: en ? "Hide Icon" : "隐藏图标") != nil)
        precondition(board.iconMenu(for: "studio").item(withTitle: en ? "Rename" : "重命名") != nil)
        precondition(board.search.field.accessibilityLabel() == (en ? "Search" : "搜索"))
        precondition(board.title.accessibilityLabel() == (en ? "Folder Name" : "文件夹名称"))
        precondition(board.message.stringValue == (en ? "No apps found" : "未找到应用"))
        precondition(board.search.field.stringValue == "XYZ-nomatch" && board.model == original)
    }
    board.search.field.stringValue = "XYZ-nomatch"
    board.updateSearch()
    check(system)
    choose(.english)
    check(.english)
    choose(.simplifiedChinese)
    check(.simplifiedChinese)
    choose(.system)
    check(system)
    board.reset()
    print("PASS live language switch, app and folder menus, gestures, accessibility and layout preservation")
}
