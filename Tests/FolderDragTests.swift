// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// 用独立面板和临时目录覆盖悬停、翻页、松手、重新读取，不投递系统拖放事件。
func checkFolderDrag() throws {
    let store = Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: store.directory) }
    let folder = "test-folder"
    let members = (0..<37).map { "item-\($0)" }
    var layout = Layout()
    for id in members { layout.apps[id] = Application(name: id, path: nil, bundleID: nil) }
    layout.pages = [[folder]]
    layout.folders[folder] = Folder(name: "测试", pages: members.paged())
    try layout.check()
    let frame = NSRect(x: 0, y: 0, width: 1800, height: 1169)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    defer { window.contentView = nil }
    let b = Board(frame: frame, model: layout, store: store)
    window.contentView = b
    // 在实际拖动使用的事件跟踪模式中等待回调。分别验证设定时长和触发结果，
    // 避免把窗口收起后系统延迟调度计时器算成翻页失败。
    func waitForHover(_ action: DragHover, delay: TimeInterval) {
        precondition(b.dragHover == action)
        let timer = b.hoverTimer!
        precondition(abs(timer.fireDate.timeIntervalSinceNow - delay) < 0.1)
        let limit = Date(timeIntervalSinceNow: delay + 2)
        while b.hoverTimer === timer && Date() < limit {
            RunLoop.main.run(mode: .eventTracking, before: Date(timeIntervalSinceNow: 0.02))
        }
        precondition(b.hoverTimer !== timer, "Drag timer did not fire for \(action)")
    }
    b.showFolder(folder)
    b.go(1)
    let plate = b.shade.plate
    let id = members[35]
    b.dragID = id
    func hover(_ x: CGFloat, _ y: CGFloat) {
        b.updateDrag(at: NSPoint(x: x, y: y), for: id)
    }
    for y in [plate.minY - 60, plate.minY + 1, plate.midY, plate.maxY - 1, plate.maxY + 60] {
        for x in [plate.minX + 75, plate.minX - 30, plate.minX - 130] {
            hover(x, y)
            precondition(b.shade.turnDirection == -1 && b.hoverTimer != nil && b.dragHover == .turn(-1))
            hover(plate.midX, y)
            precondition(b.shade.turnDirection == 0 && b.hoverTimer == nil)
        }
    }
    hover(plate.minX - 30, plate.midY)
    waitForHover(.turn(-1), delay: 0.60)
    precondition(b.folder == folder && b.page == 0 && b.dots.current == 0 && b.rootIndex == 0)
    precondition(b.activePage.ids == Array(members.prefix(35)) && b.shade.turnDirection == 0)
    precondition(b.drop == .insert(Location(folder: folder, page: 0, index: 14)))
    let last = b.grid.cell(34, folderRows: b.folderRows)
    let end = NSPoint(x: last.maxX - 1, y: last.midY)
    hover(end.x, end.y)
    precondition(b.drop == .insert(Location(folder: folder, page: 0, index: 34)))
    b.finishDrag(at: end, for: id)
    let saved = try store.load()
    precondition(saved == b.model && saved.pages == layout.pages && b.page == 0)
    precondition(saved.folders[folder]?.pages == [Array(members.prefix(34)) + [id], [members[34], members[36]]])
    precondition(b.dragID == nil && b.hoverTimer == nil && b.shade.turnDirection == 0)

    // 留出一格，再从第一页翻到第二页、拖回第一页，并直接在边框外侧松手。
    layout.folders[folder]?.pages = [Array(members.prefix(34)), Array(members.dropFirst(34))]
    b.model = layout
    b.refresh()
    b.dragID = members[0]
    b.updateDrag(at: NSPoint(x: plate.maxX + 25, y: plate.midY), for: members[0])
    precondition(b.shade.turnDirection == 1)
    b.hoverTimer?.fire()
    precondition(b.page == 1 && b.folder == folder)
    // 第二页尚有空位。连续收到同一位置的更新也不能创建第三页。
    for _ in 0..<10 { b.updateDrag(at: b.dragPoint, for: members[0]) }
    precondition(b.hoverTimer == nil && !b.extraPage && b.pageCount == 2 && b.shade.turnDirection == 0)
    b.cancelDrag()
    precondition(b.model == layout && b.hoverTimer == nil)
    b.dragID = id
    hover(plate.minX - 170, plate.midY)
    precondition(b.dragHover == .leave && b.hoverTimer != nil && b.drop == nil)
    hover(plate.minX - 20, plate.minY + 1)
    precondition(b.dragHover == .turn(-1))
    b.hoverTimer?.fire()
    b.finishDrag(at: b.dragPoint, for: id)
    let filled = try store.load()
    precondition(filled.folders[folder]?.pages == [[id] + Array(members.prefix(34)), [members[34], members[36]]])
    precondition(b.folder == folder && b.page == 0 && b.activePage.ids == filled.folders[folder]?.pages[0])
    b.dragID = id
    hover(plate.midX, 5)
    precondition(b.dragHover == .leave)
    b.hoverTimer?.fire()
    precondition(b.folder == nil && b.model == filled)
    b.cancelDrag()
    print("PASS folder edge hover, both directions, cancellation, full page, free slot, exit and persistence")

    let other = "other-folder"
    let apps = (0..<75).map { "app-\($0)" }
    var multi = Layout()
    multi.pages = [[folder, other]]
    for app in apps { multi.apps[app] = Application(name: app, path: nil, bundleID: nil) }
    multi.folders[folder] = Folder(name: "三页", pages: Array(apps.prefix(73)).paged())
    multi.folders[other] = Folder(name: "一行", pages: [Array(apps.suffix(2))])
    try multi.check()
    try store.save(multi)
    b.model = multi
    b.reset()
    let dragged = apps[70]
    func moveTo(_ point: NSPoint) { b.updateDrag(at: point, for: dragged) }
    func center(_ rect: NSRect) -> NSPoint { NSPoint(x: rect.midX, y: rect.midY) }
    let left = NSPoint(x: plate.minX - 120, y: plate.midY)
    let right = NSPoint(x: plate.maxX + 120, y: plate.midY)
    let outside = NSPoint(x: plate.midX, y: 5)
    let firstIcon = center(b.grid.iconRect(0)), secondIcon = center(b.grid.iconRect(1))

    // 从第三页向左停留，应当有足够时间在第二页松手。重复更新不重置计时。
    b.showFolder(folder, at: 2)
    b.dragID = dragged
    moveTo(left)
    b.hoverTimer?.fire()
    let delayedTurn = b.hoverTimer!
    precondition(b.page == 1 && delayedTurn.fireDate.timeIntervalSinceNow > 1.4)
    moveTo(left)
    RunLoop.main.run(until: Date().addingTimeInterval(0.9))
    precondition(b.page == 1 && b.hoverTimer === delayedTurn)
    moveTo(center(plate))
    precondition(!delayedTurn.isValid && b.hoverTimer == nil && b.page == 1)
    moveTo(left)
    precondition(b.hoverTimer!.fireDate.timeIntervalSinceNow < 0.8)
    b.hoverTimer?.fire()
    precondition(b.page == 0 && b.hoverTimer == nil)
    moveTo(right)
    b.hoverTimer?.fire()
    precondition(b.page == 1 && b.hoverTimer!.fireDate.timeIntervalSinceNow > 1.4)
    b.hoverTimer?.fire()
    precondition(b.page == 2 && b.hoverTimer == nil && !b.extraPage)
    b.cancelDrag()
    precondition(b.model == multi)
    print("PASS slow repeated turns, re-entry at edge and no blank page after partial last page")

    // 一次拖动中退出、返回原文件夹原页、再退出并进入另一个文件夹。
    let undoCount = b.history.count
    b.dragID = dragged
    func leaveFolder() {
        moveTo(outside)
        precondition(b.dragHover == .leave)
        b.hoverTimer?.fire()
        precondition(b.folder == nil && b.dragID == dragged && b.model == multi)
    }
    leaveFolder()
    moveTo(secondIcon)
    let abandoned = b.hoverTimer!
    moveTo(firstIcon)
    precondition(!abandoned.isValid && b.dragHover == .enter(folder))
    b.hoverTimer?.fire()
    precondition(b.folder == folder && b.page == 2 && b.dragID == dragged)
    moveTo(center(plate))
    leaveFolder()
    moveTo(secondIcon)
    precondition(b.dragHover == .enter(other))
    waitForHover(.enter(other), delay: 0.55)
    precondition(b.folder == other && b.dragID == dragged && b.page == 0)
    // 打开的小面板与主页面图标相距数百点，不移动或缓慢靠近都不应自动关闭。
    moveTo(secondIcon)
    moveTo(NSPoint(x: secondIcon.x, y: secondIcon.y + 90))
    precondition(b.dragHover == nil && b.drop == .merge(other))
    let cell = b.grid.cell(1, folderRows: b.folderRows)
    let between = NSPoint(x: cell.midX - 25, y: cell.midY)
    moveTo(between)
    precondition(b.drop == .insert(Location(folder: other, page: 0, index: 1)))
    let beforeRelease = try store.load()
    precondition(beforeRelease == multi && b.history.count == undoCount)
    b.finishDrag(at: between, for: dragged)
    let moved = try store.load()
    precondition(moved == b.model && moved.pages == multi.pages && b.history.count == undoCount + 1)
    precondition(moved.folders[other]?.members == [apps[73], dragged, apps[74]])
    precondition(moved.folders[folder]?.members == multi.folders[folder]?.members.filter { $0 != dragged })
    b.undoChange()
    precondition(b.model == multi)
    print("PASS uninterrupted original-folder re-entry, cross-folder drop, single save and undo")

    // 重新进入原文件夹后，可以直接在原页调整位置。
    b.showFolder(folder, at: 2)
    b.dragID = dragged
    leaveFolder()
    moveTo(firstIcon)
    b.hoverTimer?.fire()
    moveTo(center(plate))
    b.finishDrag(at: b.dragPoint, for: dragged)
    let reordered = try store.load()
    precondition(b.folder == folder && b.page == 2 && b.model == reordered)
    precondition(reordered.folders[folder]?.pages[2] == [apps[71], apps[72], dragged])
    b.undoChange()
    precondition(b.model == multi)

    // 在原文件夹上快速松手应保留位置，取消悬停也不能留下会触发的计时器。
    b.showFolder(folder, at: 2)
    b.dragID = dragged
    leaveFolder()
    moveTo(firstIcon)
    let quickRelease = b.hoverTimer!
    b.finishDrag(at: firstIcon, for: dragged)
    precondition(!quickRelease.isValid && b.model == multi && b.history.count == undoCount)
    b.dragID = dragged
    moveTo(secondIcon)
    let cancelled = b.hoverTimer!
    b.cancelDrag()
    precondition(!cancelled.isValid && b.model == multi && b.dragHover == nil)

    // 末页确实已满时仍能新建一页，取消后不应留下临时空页。
    multi.folders[folder]?.pages = Array(apps.prefix(70)).paged()
    multi.folders[other]?.pages = [Array(apps.suffix(5))]
    try multi.check()
    b.model = multi
    b.showFolder(folder, at: 1)
    b.dragID = apps[0]
    b.updateDrag(at: right, for: apps[0])
    b.hoverTimer?.fire()
    precondition(b.page == 2 && b.pageCount == 3 && b.extraPage && b.hoverTimer == nil)
    b.cancelDrag()
    b.refresh()
    precondition(b.page == 1 && b.pageCount == 2 && b.model == multi)
    print("PASS quick return, hover cancellation and full last page")
}
