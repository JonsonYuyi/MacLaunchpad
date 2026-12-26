// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// 跟着指针移动的图标固定在整个启动台上方，不参与命中测试或页面动画。
final class DragPreview: NSImageView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension Board {
    func closeRect(_ i: Int) -> NSRect {
        let r = grid.iconRect(i, folderRows: folderRows)
        return NSRect(x: r.minX + grid.icon * 0.10 - 10, y: r.minY + grid.icon * 0.10 - 10, width: 20, height: 20)
    }
    func hit(_ point: NSPoint) -> Int? {
        ids.indices.first { i in
            let r = grid.iconRect(i, folderRows: folderRows)
            return NSRect(x: r.minX, y: r.minY, width: r.width, height: r.height + grid.font + 4).contains(point)
        }
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        window?.makeFirstResponder(self)
        start = convert(event.locationInWindow, from: nil)
        if pageCount > 1 && dots.frame.contains(start) {
            go(Int((start.x - dots.frame.minX) / 20))
            return
        }
        if editing, let i = ids.indices.first(where: { removable.contains(ids[$0]) && closeRect($0).contains(start) }) {
            removeItem(ids[i])
            return
        }
        guard let index = hit(start) else {
            if folder != nil && shade.plate.contains(start) { setEditing(false); return }
            if results != nil { hide() } else { escape() }
            return
        }
        if event.modifierFlags.contains(.command), let url = model.apps[ids[index]]?.url, Catalog.exists(url) {
            hide()
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return
        }
        pressed = ids[index]
        selected = nil
        activePage.needsDisplay = true
        holdTimer?.invalidate()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.57, repeats: false) { [weak self] _ in
            if self?.pressed != nil { self?.setEditing(true) }
        }
    }
    override func mouseUp(with event: NSEvent) {
        holdTimer?.invalidate()
        let point = convert(event.locationInWindow, from: nil)
        if dragPreview != nil, let id = dragID {
            if bounds.contains(point) && results == nil { finishDrag(at: point, for: id) }
            else { cancelDrag() }
            refresh()
            return
        }
        let id = pressed
        pressed = nil
        activePage.needsDisplay = true
        if let id, let i = hit(point), ids[i] == id, !editing || model.folders[id] != nil { activate(id) }
    }
}

// 同一次拖动只等待一个动作。移开、取消或松手都会撤销还未执行的动作。
enum DragHover: Equatable {
    case turn(Int)
    case enter(String)
    case leave
}

extension Board: NSDraggingSource {
    static let dragType = NSPasteboard.PasteboardType("io.github.jonsonyuyi.MacLaunchpad.icon")
    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if dragID == nil {
            guard let id = pressed, hypot(p.x - start.x, p.y - start.y) > 5,
                  let i = ids.firstIndex(of: id) else { return }
            holdTimer?.invalidate()
            pressed = nil
            dragID = id
            let rect = grid.iconRect(i, folderRows: folderRows)
            dragOffset = NSPoint(x: start.x - rect.minX, y: start.y - rect.minY)
            let preview = DragPreview(frame: rect)
            preview.imageScaling = .scaleProportionallyUpOrDown
            preview.image = art.image(id, layout: model)
            preview.wantsLayer = true
            preview.alphaValue = 0.95
            addSubview(preview)
            dragPreview = preview
            activePage.needsDisplay = true
        }
        guard let id = dragID, let preview = dragPreview else { return }
        preview.setFrameOrigin(NSPoint(x: p.x - dragOffset.x, y: p.y - dragOffset.y))
        // 离开文件夹仍是同一次内部拖动。只在真正到达 Dock 边缘或另一块屏幕时
        // 才把应用文件交给系统，避免刚拿起图标就让窗口失去前台。
        if shouldExport(at: p), let url = model.apps[id]?.url, Catalog.exists(url) {
            beginFileDrag(id, url: url, frame: preview.frame, event: event)
        } else if results == nil {
            updateDrag(at: p, for: id)
        }
    }

    private func shouldExport(at point: NSPoint) -> Bool {
        if !bounds.contains(point) { return true }
        guard let screen = window?.screen else { return false }
        let frame = screen.frame, desktop = screen.visibleFrame
        if desktop.minX > frame.minX { return point.x <= 3 }
        if desktop.maxX < frame.maxX { return point.x >= bounds.maxX - 3 }
        return point.y >= bounds.maxY - 3
    }

    private func beginFileDrag(_ id: String, url: URL, frame: NSRect, event: NSEvent) {
        stopDragHover()
        removeDragPreview()
        let paste = NSPasteboardItem()
        paste.setString(id, forType: Self.dragType)
        paste.setString(url.absoluteString, forType: .fileURL)
        let item = NSDraggingItem(pasteboardWriter: paste)
        item.setDraggingFrame(frame, contents: art.image(id, layout: model))
        // 外部文件拖放期间由应用的失活回调处理切换，避免系统中途撤掉拖动源。
        fileDragHidesOnDeactivate = window?.hidesOnDeactivate
        window?.hidesOnDeactivate = false
        beginDraggingSession(with: [item], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        if context == .withinApplication { return .move }
        return dragID.flatMap { model.apps[$0]?.url } != nil ? [.copy, .link] : []
    }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if let oldValue = fileDragHidesOnDeactivate {
            window?.hidesOnDeactivate = oldValue
            fileDragHidesOnDeactivate = nil
        }
        cancelDrag()
        refresh()
    }
    func stopDragHover() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        dragHover = nil
        dragEntryPoint = nil
        shade.turnDirection = 0
        drop = nil
    }
    func cancelDrag() {
        stopDragHover()
        removeDragPreview()
        dragID = nil
        extraPage = false
    }
    private func removeDragPreview() {
        dragPreview?.removeFromSuperview()
        dragPreview = nil
    }

    // 把面板外侧大部分留给拖放，最外面仍留出明确的退出区域。
    private var folderDragBounds: NSRect {
        let plate = shade.plate
        let side = max(0, min(plate.minX, bounds.maxX - plate.maxX))
        let vertical = max(0, min(plate.minY, bounds.maxY - plate.maxY))
        return plate.insetBy(dx: -min(grid.dx * 0.8, side * 0.70),
                             dy: -min(grid.dy * 0.85, vertical * 0.64))
    }

    // 从主页面悬停打开的短文件夹可能离指针很远。等指针移进来之前，
    // 原地松手等同于直接放在文件夹图标上，向面板靠近也不会触发退出。
    private func approachingFolder(_ point: NSPoint) -> Bool {
        guard let origin = dragEntryPoint else { return false }
        if hypot(point.x - origin.x, point.y - origin.y) < 12 { return true }
        let area = folderDragBounds
        guard !area.contains(origin), !area.contains(point) else { return false }
        func distance(_ p: NSPoint) -> CGFloat {
            hypot(max(0, area.minX - p.x, p.x - area.maxX), max(0, area.minY - p.y, p.y - area.maxY))
        }
        return distance(point) <= distance(origin) + 12
    }

    func destination(_ point: NSPoint, for id: String) -> Drop? {
        var p = point
        if let folder {
            if approachingFolder(point) { return .merge(folder) }
            guard folderDragBounds.contains(point) else { return nil }
            let first = grid.cell(0, folderRows: folderRows)
            let last = grid.cell(folderRows * Layout.columns - 1, folderRows: folderRows)
            p.x = min(last.maxX - 1, max(first.minX, p.x))
            p.y = min(last.maxY - 1, max(first.minY, p.y))
        }
        var slot = ids.count
        for (index, other) in ids.enumerated() {
            let cell = grid.cell(index, folderRows: folderRows)
            guard cell.contains(p) else { continue }
            let icon = grid.iconRect(index, folderRows: folderRows)
            let inset = grid.icon * (model.folders[other] == nil ? 0.20 : 0.08)
            if folder == nil && model.apps[id] != nil && other != id &&
                icon.insetBy(dx: inset, dy: inset).contains(p) {
                return .merge(other)
            }
            slot = index + (p.x > cell.midX ? 1 : 0)
            break
        }
        // 跨页拖到满页末尾时，给新图标留出最后一格，原末项顺延到下一页。
        if folder != nil && slot == Layout.capacity && !ids.contains(id) { slot -= 1 }
        return .insert(Location(folder: folder, page: page, index: slot))
    }
    private var canTurnRight: Bool {
        if page + 1 < lists.count { return true }
        // 文件夹末页有空位时直接放置，不显示多余的箭头或空白页。
        return page == lists.count - 1 && (folder == nil || ids.count == Layout.capacity)
    }

    private func hoverAction(at p: NSPoint) -> DragHover? {
        guard let drop else { return .leave }
        if case .merge(let target) = drop {
            return folder == nil && model.folders[target] != nil ? .enter(target) : nil
        }
        let rect = folder == nil ? bounds : shade.plate
        let width: CGFloat = folder == nil ? 34 : min(88, grid.dx * 0.40)
        if p.x < rect.minX + width && page > 0 { return .turn(-1) }
        if p.x > rect.maxX - width && canTurnRight { return .turn(1) }
        return nil
    }

    private func scheduleHover(_ action: DragHover?, afterTurn: Bool) {
        guard dragHover != action else { return }
        hoverTimer?.invalidate()
        hoverTimer = nil
        dragHover = action
        shade.turnDirection = 0
        guard let action else { return }
        let delay: TimeInterval
        switch action {
        case .enter: delay = 0.55
        case .leave: delay = 0.35
        case .turn(let sign):
            if folder != nil { shade.turnDirection = sign }
            // 持续贴边时，为翻页动画和放置图标留时间。离开后重新贴边可主动加快。
            delay = folder == nil ? 0.58 : (afterTurn ? 1.60 : 0.60)
        }
        let originPage = page
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] timer in
            guard let b = self, b.hoverTimer === timer, let id = b.dragID else { return }
            b.stopDragHover()
            guard b.page == originPage else {
                b.updateDrag(at: b.dragPoint, for: id)
                return
            }
            switch action {
            case .turn(let sign):
                if sign > 0 && b.page == b.lists.count - 1 && b.canTurnRight { b.extraPage = true }
                b.go(b.page + sign)
                b.updateDrag(at: b.dragPoint, for: id, afterTurn: true)
            case .leave:
                b.showFolder(nil)
                b.updateDrag(at: b.dragPoint, for: id)
            case .enter(let target):
                guard b.folder == nil, b.ids.contains(target), b.model.folders[target] != nil else { return }
                let entryPage = b.model.folders[target]?.pages.firstIndex { $0.contains(id) } ?? 0
                b.showFolder(target, at: entryPage)
                b.dragEntryPoint = b.dragPoint
                b.updateDrag(at: b.dragPoint, for: id)
            }
        }
        hoverTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let id = dragID else {
            return sender.draggingPasteboard.availableType(from: [.fileURL]) != nil ? .copy : []
        }
        guard results == nil else { return [] }
        updateDrag(at: convert(sender.draggingLocation, from: nil), for: id)
        return .move
    }
    func updateDrag(at p: NSPoint, for id: String, afterTurn: Bool = false) {
        dragPoint = p
        drop = destination(p, for: id)
        if let folder, drop != .merge(folder) { dragEntryPoint = nil }
        scheduleHover(hoverAction(at: p), afterTurn: afterTurn)
    }
    override func draggingExited(_ sender: NSDraggingInfo?) {
        stopDragHover()
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let id = dragID else {
            let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
            let additions = urls.compactMap { Catalog.application($0, includeHelpers: true) }
            guard !additions.isEmpty else { return false }
            change { l in
                for app in additions {
                    if let key = l.apps.first(where: { $0.value.path == app.path })?.key {
                        l.restore(key)
                    } else {
                        let key = UUID().uuidString
                        l.apps[key] = app
                        l.append(key, to: self.folder)
                    }
                }
            }
            return true
        }
        guard results == nil else { return false }
        finishDrag(at: convert(sender.draggingLocation, from: nil), for: id)
        return true
    }
    func finishDrag(at p: NSPoint, for id: String) {
        let target = destination(p, for: id) ?? .insert(Location(folder: nil, page: rootIndex, index: model.pages[rootIndex].count))
        cancelDrag()
        change { _ = $0.move(id, target) }
        if folder != nil, model.location(of: id)?.folder == nil { showFolder(nil) }
        if let pos = model.location(of: id), pos.folder == folder { page = pos.page; refresh() }
    }
}
