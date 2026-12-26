// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// 只绘制应用自己的视图，不截桌面。测试使用独立的临时布局和假的启动回调。
func renderPreview(_ board: Board, screen: NSScreen, directory: URL) throws {
    board.prepare(screen)
    let model = board.model
    func save(_ name: String) throws {
        board.layoutSubtreeIfNeeded()
        board.displayIfNeeded()
        let rect = board.bounds
        guard let rep = board.bitmapImageRepForCachingDisplay(in: rect) else { throw LayoutError.invalid }
        board.cacheDisplay(in: rect, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { throw LayoutError.invalid }
        try data.write(to: directory.appendingPathComponent(name + ".png"), options: .atomic)
    }
    try save("Home")
    if model.pages.count > 1 {
        board.page = 1
        board.refresh()
        try save("Page2")
    }
    if let id = model.folders.max(by: { $0.value.members.count < $1.value.members.count })?.key {
        board.showFolder(id)
        try save("Folder")
        if board.pageCount > 1 {
            board.page = 1
            board.refresh()
            try save("Folder2")
        }
        board.escape()
        precondition(board.folder == nil)
    }
    board.reset()
    board.search.field.stringValue = L10n.previewTerm.text
    board.updateSearch()
    try save("Search")
    board.escape()
    precondition(board.results == nil)
    board.setEditing(true)
    try save("Edit")
    board.setEditing(false)
    var opened: URL?
    board.launch = { opened = $0 }
    if let id = model.visibleApps.first(where: { Catalog.exists(model.apps[$0]?.url) }) {
        board.activate(id)
        precondition(opened == model.apps[id]?.url)
    }
    let stored = try Store.read(board.store.current)
    precondition(stored == model)
    print("PASS offscreen UI. Pages \(model.pages.map(\.count)), \(model.folders.count) folders, \(model.apps.count) apps, wallpaper \(board.backdrop.picture != nil)")
}
