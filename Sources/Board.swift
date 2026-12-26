// SPDX-License-Identifier: GPL-3.0-only
import AppKit

final class PageView: FlatView {
    weak var board: Board?
    var ids = [String]()
    var rows = 0

    override func draw(_ dirtyRect: NSRect) {
        guard let b = board else { return }
        let grid = b.grid
        let active = self === b.activePage
        NSGraphicsContext.current?.imageInterpolation = .high
        for (i, id) in ids.enumerated() {
            let cell = grid.cell(i, folderRows: rows)
            let rect = grid.iconRect(i, folderRows: rows)
            if !cell.intersects(dirtyRect) { continue }
            let missing = b.model.apps[id].map { !Catalog.exists($0.url) } ?? false
            let pressed = b.pressed == id || b.dragID == id
            if active && (b.selected == i || b.drop == .merge(id)) {
                let highlight = NSBezierPath(roundedRect: rect.insetBy(dx: -2, dy: -2), xRadius: grid.icon * 0.22, yRadius: grid.icon * 0.22)
                NSColor.white.withAlphaComponent(b.drop == .merge(id) ? 0.42 : 0.20).setFill()
                highlight.fill()
            }
            NSGraphicsContext.saveGraphicsState()
            if active && b.editing && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let spin = NSAffineTransform()
                spin.translateX(by: rect.midX, yBy: rect.midY)
                spin.rotate(byDegrees: 1.7 * sin(Double(i * 7) + Date.timeIntervalSinceReferenceDate * 32))
                spin.translateX(by: -rect.midX, yBy: -rect.midY)
                spin.concat()
            }
            let icon = b.art.image(id, layout: b.model)
            icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: pressed ? 0.48 : (missing ? 0.45 : 1),
                      respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            let title = NSRect(x: cell.minX + 6, y: rect.maxY + 2, width: cell.width - 12, height: grid.font + 9)
            label(b.model.name(id), in: title, size: grid.font, weight: .regular, dim: missing)
            if active && b.editing && b.removable.contains(id) {
                let button = b.closeRect(i)
                NSColor(white: 0.88, alpha: 1).setFill()
                NSBezierPath(ovalIn: button).fill()
                let x = NSBezierPath()
                let center = NSPoint(x: button.midX, y: button.midY)
                for sign: CGFloat in [-1,1] {
                    x.move(to: NSPoint(x: center.x - 3, y: center.y - sign * 3))
                    x.line(to: NSPoint(x: center.x + 3, y: center.y + sign * 3))
                }
                x.lineWidth = 1.6
                x.lineCapStyle = .round
                NSColor.darkGray.setStroke()
                x.stroke()
            }
        }
        if active, case .insert(let dest) = b.drop, dest.folder == b.folder, dest.page == b.page {
            let i = min(dest.index, Layout.capacity - 1)
            let cell = grid.cell(i, folderRows: rows)
            let x = dest.index == Layout.capacity ? cell.maxX : cell.minX
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(roundedRect: NSRect(x: x - 1.5, y: cell.midY - grid.icon * 0.4, width: 3, height: grid.icon * 0.8),
                         xRadius: 1.5, yRadius: 1.5).fill()
        }
    }
}

final class FolderShade: FlatView {
    var plate: NSRect = .zero
    var turnDirection = 0 {
        didSet { if turnDirection != oldValue { needsDisplay = true } }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.40).setFill()
        bounds.fill()
        let path = NSBezierPath(roundedRect: plate, xRadius: 34, yRadius: 34)
        NSGradient(starting: .white.withAlphaComponent(0.24), ending: .white.withAlphaComponent(0.14))?.draw(in: path, angle: 90)
        NSColor.white.withAlphaComponent(0.3).setStroke()
        path.stroke()
        guard turnDirection != 0 else { return }
        let sign = CGFloat(turnDirection)
        let x = plate.midX + sign * (plate.width / 2 + 18)
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: x, y: plate.midY - 8))
        arrow.line(to: NSPoint(x: x + sign * 7, y: plate.midY))
        arrow.line(to: NSPoint(x: x, y: plate.midY + 8))
        arrow.lineWidth = 2.5
        arrow.lineJoinStyle = .round
        arrow.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.85).setStroke()
        arrow.stroke()
    }
}

final class Indicators: FlatView {
    var count = 0, current = 0
    override func draw(_ dirtyRect: NSRect) {
        guard count > 1 else { return }
        for p in 0..<count {
            let r = NSRect(x: CGFloat(p) * 20 + 6, y: 8, width: 8, height: 8)
            NSColor.white.withAlphaComponent(p == current ? 1 : 0.23).setFill()
            NSBezierPath(ovalIn: r).fill()
        }
    }
}

final class Board: NSView, NSTextFieldDelegate {
    var model: Layout
    let store: Store
    let art = Artwork(), wallpaper = Wallpaper()
    var grid: Grid
    let backdrop = Backdrop(), shade = FolderShade(), dots = Indicators()
    // 两页始终挂载在同一父视图上，切页时只交换 Swift 引用。
    let pageStrip = FlatView()
    var activePage = PageView(), neighbor = PageView()
    var anchorX: CGFloat = 0
    let search = SearchBox(frame: .zero), title = NSTextField(), message = NSTextField(labelWithString: "")
    var rootIndex = 0, folderIndex = 0, searchIndex = 0
    var folder: String?
    var results: [[String]]?
    var selected: Int?
    var editing = false
    var removable = Set<String>()
    var shakeTimer: Timer?, holdTimer: Timer?, hoverTimer: Timer?
    var dragHover: DragHover?
    var dragEntryPoint: NSPoint?
    var extraPage = false
    var dragPoint = NSPoint.zero
    var pressed: String?, dragID: String?
    var dragPreview: DragPreview?
    var dragOffset = NSPoint.zero
    var fileDragHidesOnDeactivate: Bool?
    var start = NSPoint.zero
    var drop: Drop? { didSet { if drop != oldValue { activePage.needsDisplay = true } } }
    var history = [Layout]()
    var hide: () -> Void = {}
    var launch: (URL) -> Void = { _ in }
    var motion = PageMotion()
    var wheelEnd: Timer?
    var lastWheel = TimeInterval.zero
    var slideEnds: CFTimeInterval = 0
    var heldOption = false
    var isInPanel = false
    var lists: [[String]] { results ?? model.pages(in: folder) }
    var page: Int {
        get { results != nil ? searchIndex : (folder == nil ? rootIndex : folderIndex) }
        set {
            if results != nil { searchIndex = newValue }
            else if folder == nil { rootIndex = newValue }
            else { folderIndex = newValue }
        }
    }
    var pageCount: Int { lists.count + (extraPage ? 1 : 0) }
    var ids: [String] { page >= 0 && page < lists.count ? lists[page] : [] }
    var folderRows: Int {
        guard let folder else { return 0 }
        let maximum = model.folders[folder]?.pages.map(\.count).max() ?? 1
        return min(5, max(1, (maximum + 6) / 7))
    }

    init(frame: NSRect, model: Layout, store: Store) {
        self.model = model
        self.store = store
        grid = Grid(frame.size, safeTop: 0)
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        appearance = NSAppearance(named: .darkAqua)
        for view in [backdrop, shade, pageStrip, dots, search, title, message] {
            view.wantsLayer = true
            addSubview(view)
        }
        pageStrip.clipsToBounds = false
        pageStrip.layer?.masksToBounds = false
        for view in [activePage, neighbor] {
            view.board = self
            view.wantsLayer = true
            pageStrip.addSubview(view)
        }
        neighbor.isHidden = true
        title.alignment = .center
        title.textColor = .white
        title.font = .systemFont(ofSize: 29, weight: .medium)
        title.drawsBackground = false
        title.focusRingType = .none
        title.isBordered = false
        title.usesSingleLineMode = true
        title.isEditable = true
        title.delegate = self
        title.setAccessibilityLabel(L10n.folderName.text)
        search.field.delegate = self
        search.clear.target = self
        search.clear.action = #selector(resetSearch)
        message.alignment = .center
        message.font = .systemFont(ofSize: 23, weight: .regular)
        message.textColor = .white
        registerForDraggedTypes([Self.dragType, .fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit == backdrop || hit == message ? self : hit
    }

    func prepare(_ screen: NSScreen) {
        frame = NSRect(origin: .zero, size: screen.frame.size)
        grid = Grid(frame.size, safeTop: screen.safeAreaInsets.top)
        backdrop.frame = bounds
        #if !MOTION_TEST
        backdrop.picture = wallpaper.render(screen: screen)
        #endif
        shade.frame = bounds
        pageStrip.frame = bounds
        activePage.frame = bounds
        neighbor.frame = bounds
        search.frame = NSRect(x: round(bounds.midX - 125), y: grid.searchY, width: 250, height: 25)
        message.frame = NSRect(x: 0, y: bounds.midY - 20, width: bounds.width, height: 40)
        reset()
    }
    func reset() {
        holdTimer?.invalidate()
        cancelDrag()
        heldOption = false
        setEditing(false)
        pressed = nil
        selected = nil
        folder = nil
        results = nil
        search.field.stringValue = ""
        search.update()
        rootIndex = 0
        refresh()
        window?.makeFirstResponder(self)
    }
    func refresh() {
        if let f = folder, model.folders[f] == nil { folder = nil }
        let showingFolder = folder != nil
        rootIndex = min(rootIndex, model.pages.count - 1 + ((extraPage && !showingFolder) ? 1 : 0))
        page = max(0, min(page, pageCount - 1))
        if let i = selected, i >= ids.count { selected = nil }
        endPan()
        activePage.rows = folderRows
        activePage.ids = ids
        activePage.needsDisplay = true
        search.isHidden = showingFolder
        shade.isHidden = !showingFolder
        title.isHidden = !showingFolder
        if let folder {
            let rect = grid.folderRect(rows: folderRows)
            shade.plate = rect
            shade.needsDisplay = true
            title.frame = NSRect(x: bounds.midX - rect.width * 0.38, y: max(5,rect.minY - 59), width: rect.width * 0.76, height: 40)
            if title.currentEditor() == nil { title.stringValue = model.name(folder) }
        }
        updateIndicators()
    }
    func updateIndicators() {
        let showingFolder = folder != nil
        dots.count = pageCount
        dots.current = page
        dots.frame = NSRect(x: bounds.midX - CGFloat(pageCount)*10 - 1, y: showingFolder ? shade.plate.maxY - 27 : grid.bottom - 12,
                            width: CGFloat(pageCount)*20, height: 24)
        dots.needsDisplay = true
        message.isHidden = !ids.isEmpty || extraPage
        message.stringValue = results == nil ? L10n.emptyPage.text : L10n.noResults.text
    }

    func setEditing(_ value: Bool) {
        guard editing != value else { return }
        editing = value
        shakeTimer?.invalidate()
        if value {
            removable = Set(model.visibleApps.filter { canTrash($0) || !Catalog.exists(model.apps[$0]?.url) })
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                shakeTimer = Timer.scheduledTimer(withTimeInterval: 1/25, repeats: true) { [weak self] _ in self?.activePage.needsDisplay = true }
            }
        }
        activePage.needsDisplay = true
    }

    func showFolder(_ id: String?, at index: Int = 0) {
        guard folder != id else { return }
        stopDragHover()
        window?.makeFirstResponder(self)
        folder = id
        folderIndex = index
        selected = nil
        extraPage = false
        refresh()
        if id != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for view in [shade, activePage, title] {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.toValue = 1
                fade.duration = 0.17
                view.layer?.add(fade, forKey: "open")
            }
        }
    }
    func activate(_ id: String) {
        if model.folders[id] != nil { showFolder(id); return }
        guard let app = model.apps[id] else { return }
        if let url = app.url, Catalog.exists(url) { launch(url) }
        else if let url = Catalog.find(app.bundleID) { launch(url) }
        else { tell(L10n.missingTitle.format(app.name), L10n.missingDetail.text) }
    }
    @objc func resetSearch() {
        search.field.stringValue = ""
        window?.makeFirstResponder(self)
        updateSearch()
    }
    func updateSearch() {
        let q = search.field.stringValue
        search.update()
        results = q.isEmpty ? nil : model.matches(q).paged()
        searchIndex = 0
        selected = results == nil || ids.isEmpty ? nil : 0
        refresh()
    }
    func controlTextDidChange(_ obj: Notification) {
        if obj.object as? NSTextField == search.field { updateSearch() }
    }
    func controlTextDidEndEditing(_ obj: Notification) {
        if obj.object as? NSTextField == title, let id = folder, model.folders[id] != nil {
            let name = title.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty && name != model.name(id) { change { $0.folders[id]?.name = name } }
            title.stringValue = model.name(id)
        }
    }
    func escape() {
        if dragPreview != nil { cancelDrag(); refresh() }
        else if editing { setEditing(false) }
        else if folder != nil { showFolder(nil) }
        else if results != nil { resetSearch() }
        else { hide() }
    }

    func handleKey(_ event: NSEvent) -> Bool {
        guard !isInPanel else { return false }
        if dragPreview != nil {
            if event.keyCode == 53 { escape() }
            return true
        }
        if (window?.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
        let code = event.keyCode
        if title.currentEditor() != nil {
            if code == 53 { title.stringValue = folder.map(model.name) ?? "" }
            if [53,36,76].contains(code) { window?.makeFirstResponder(self); return true }
            return false
        }
        let cmd = event.modifierFlags.contains(.command)
        switch code {
        case 53: escape()
        case 36, 76:
            if !ids.isEmpty { activate(ids[selected ?? 0]) }
        case 123,124,125,126:
            let sign = code == 123 || code == 126 ? -1 : 1
            if cmd && (code == 123 || code == 124) { go(page + sign); return true }
            if let current = selected {
                let next = current + ((code == 123 || code == 124) ? sign : sign * 7)
                if ids.indices.contains(next) { selected = next }
                else if code == 123 || code == 124 {
                    if (0..<pageCount).contains(page + sign) {
                        go(page + sign)
                        selected = sign > 0 ? 0 : max(0, ids.count - 1)
                    }
                }
            } else if !ids.isEmpty { selected = 0 }
            activePage.needsDisplay = true
        case 116,121: go(page + (code == 116 ? -1 : 1))
        default: return false
        }
        return true
    }
    override func keyDown(with event: NSEvent) {
        guard !event.modifierFlags.contains(.command), !event.modifierFlags.contains(.control),
              let string = event.characters, !string.isEmpty, string.rangeOfCharacter(from: .controlCharacters) == nil,
              event.modifierFlags.intersection(.function).isEmpty else { super.keyDown(with: event); return }
        if folder != nil { showFolder(nil) }
        setEditing(false)
        window?.makeFirstResponder(search.field)
        search.field.currentEditor()?.keyDown(with: event)
    }
}
