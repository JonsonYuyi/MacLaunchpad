// SPDX-License-Identifier: GPL-3.0-only
import AppKit

final class LaunchWindow: NSWindow {
    var isDismissing = false
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func sendEvent(_ event: NSEvent) {
        let closing = isDismissing || (NSApp.delegate as? Delegate)?.desktopReturn?.released == true
        if closing && [.keyDown, .scrollWheel, .leftMouseDown, .rightMouseDown].contains(event.type) { return }
        if let board = contentView as? Board, !board.isInPanel {
            if event.type == .keyDown && board.handleKey(event) { return }
            if event.type == .flagsChanged {
                let option = event.modifierFlags.contains(.option)
                if option != board.heldOption {
                    board.heldOption = option
                    board.setEditing(option)
                }
            }
            if event.type == .scrollWheel { board.scrollWheel(with: event); return }
        }
        super.sendEvent(event)
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    var window: LaunchWindow!
    var board: Board!
    // 每次显示或收起都有独立序号。中途重新唤出时，旧的完成回调失效。
    var transitionID = 0
    var savedOptions: NSApplication.PresentationOptions?
    var lastShow = TimeInterval.zero
    var preview: URL?
    @MainActor lazy var updates = SoftwareUpdates()
    var gestureMode = GestureMode.off
    var externalTrackpad = false
    var trackpad: TrackpadInput?
    var desktopReturn: DesktopReturn?
    var restoringDesktop = false
    var sleeping = false
    var displayAsleep = false
    var sessionInactive = false
    var activeScreen: NSScreen? {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let screen = activeScreen else { NSApp.terminate(nil); return }
        do {
            #if MOTION_TEST
            let layout = try Store.read(Store.standard.original)
            let store = Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            #else
            let store = preview.map { Store(directory: $0.appendingPathComponent("PreviewState")) } ?? Store.standard
            let layout = try store.load()
            #endif
            window = LaunchWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            // 启动台只在本应用处于前台时覆盖桌面。切走时由 AppKit 立即撤下窗口。
            window.level = .normal
            window.hidesOnDeactivate = true
            window.animationBehavior = .none
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
            board = Board(frame: NSRect(origin: .zero, size: screen.frame.size), model: layout, store: store)
            board.hide = { [weak self] in self?.dismiss() }
            board.launch = { [weak self] url in
                self?.dismiss()
                NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
                    if let error {
                        DispatchQueue.main.async {
                            self?.show()
                            self?.board.tell(L10n.cannotOpen.text, error.localizedDescription)
                        }
                    }
                }
            }
            window.contentView = board
            if let preview {
                try renderPreview(board, screen: screen, directory: preview)
                exit(0)
            }
            #if MOTION_TEST
            checkAnimation(self)
            #else
            installMenu()
            show()
            restoreGestures()
            updates.start()
            NotificationCenter.default.addObserver(self, selector: #selector(displayChanged),
                name: NSApplication.didChangeScreenParametersNotification, object: nil)
            #endif
        } catch {
            if preview != nil { fputs("\(error)\n", stderr); exit(1) }
            let alert = NSAlert(error: error)
            alert.runModal()
            NSApp.terminate(nil)
        }
    }
    func applicationWillTerminate(_ notification: Notification) { stopGestures() }
    func installMenu() {
        let menu = NSMenu()
        let app = NSMenu(title: "MacLaunchpad")
        app.addItem(withTitle: L10n.dismiss.text, action: #selector(dismiss), keyEquivalent: "w").target = self
        app.addItem(withTitle: L10n.quit.text, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        let edit = NSMenu(title: L10n.edit.text)
        for (key, name, action) in [("x",L10n.cut.text,"cut:"), ("c",L10n.copy.text,"copy:"), ("v",L10n.paste.text,"paste:"), ("a",L10n.selectAll.text,"selectAll:")] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        let layout = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        layout.identifier = Board.layoutMenuID
        layout.submenu = board.layoutMenu()
        NSApp.mainMenu = menu
    }
    @objc func displayChanged() {
        guard NSApp.isActive, window.isVisible, !window.isDismissing, !board.isInPanel, let screen = activeScreen else { return }
        // 菜单栏切换也可能触发屏幕通知，不能因此重置到第一页。
        if screen.frame != window.frame { show() }
    }
    func show() {
        guard board != nil, !board.isInPanel else { return }
        // 激活是异步请求。未获得前台时不展示覆盖窗口，也不接管菜单栏。
        // 已经处于前台的应用被再次点击时，系统未必发出新的切换通知。
        guard NSApp.isActive else {
            if NSApp.isHidden { NSApp.unhide(nil) }
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        guard let screen = activeScreen else { return }
        cancelDesktopReturn()
        #if !MOTION_TEST
        if gestureMode != .off && trackpad == nil { startGestures() }
        #endif
        let reversing = window.isDismissing && window.frame == screen.frame
        transitionID += 1
        window.isDismissing = false
        if savedOptions == nil { savedOptions = NSApp.presentationOptions }
        // 隐藏顶部菜单栏，同时允许用户从下边缘调出 Dock，不新建 Space。
        NSApp.presentationOptions = [.autoHideMenuBar, .autoHideDock]
        window.setFrame(screen.frame, display: false)
        if !reversing { board.prepare(screen) }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(board)
        lastShow = ProcessInfo.processInfo.systemUptime
        animateVisibility(showing: true, reversing: reversing)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self, transitionID] in
            guard let self, self.transitionID == transitionID, self.window.isVisible, !self.window.isDismissing,
                  !self.board.editing, self.board.dragID == nil, !self.board.isInPanel else { return }
            #if !MOTION_TEST
            self.board.scanInBackground()
            if NSApp.isActive, self.window.isKeyWindow, self.board.pressed == nil,
               self.board.motion.offset == 0, CACurrentMediaTime() > self.board.slideEnds,
               self.board.results == nil, self.board.folder == nil, NSApp.modalWindow == nil {
                self.updates.showPendingReminder()
            }
            #endif
        }
    }
    // 缩放整个图标组。翻页使用 sublayerTransform，两种动画可以同时进行。
    private func restingTransform() -> CATransform3D {
        let layer = board.pageStrip.layer!
        let scale: CGFloat = 0.925
        var value = CATransform3DMakeScale(scale, scale, 1)
        value.m41 = (0.5 - layer.anchorPoint.x) * layer.bounds.width * (1 - scale)
        value.m42 = (0.5 - layer.anchorPoint.y) * layer.bounds.height * (1 - scale)
        return value
    }

    private func animateVisibility(showing: Bool, reversing: Bool) {
        guard let root = board.layer, let icons = board.pageStrip.layer else {
            if !showing { finishDismissal() }
            return
        }
        let id = transitionID
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let spread = !showing && desktopReturn?.released == true
        let restoring = spread && desktopReturn?.requestedRestore == true
        let duration: TimeInterval
        if spread { duration = restoring ? 0.16 : 0.13 }
        else if reduceMotion { duration = 0.14 }
        else { duration = showing ? 0.22 : 0.25 }
        let easing = restoring ? CAMediaTimingFunction(controlPoints: 0.73, 0, 0.76, 0.90)
            : CAMediaTimingFunction(controlPoints: 0.28, 0.05, 0.25, 1)
        let startOpacity = reversing ? root.presentation()?.opacity : nil
        let startTransform = reversing || icons.animation(forKey: "spread") != nil ? icons.presentation()?.transform : nil
        let rest = restingTransform()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        icons.removeAnimation(forKey: "spread")
        if !showing {
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, self.transitionID == id, self.window.isDismissing else { return }
                self.finishDismissal()
            }
        }
        // 收起时保持最后一帧透明，直到窗口真正隐藏，避免回到不透明的模型层。
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = startOpacity ?? (showing ? Float(0) : Float(1))
        fade.toValue = showing ? 1 : 0
        fade.duration = duration
        fade.timingFunction = easing
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = showing
        root.add(fade, forKey: "visibility")
        if !reduceMotion {
            let zoom = CABasicAnimation(keyPath: "transform")
            zoom.fromValue = NSValue(caTransform3D: startTransform ?? (showing ? rest : CATransform3DIdentity))
            zoom.toValue = NSValue(caTransform3D: showing ? CATransform3DIdentity : rest)
            zoom.duration = duration
            zoom.timingFunction = easing
            zoom.fillMode = .forwards
            zoom.isRemovedOnCompletion = showing
            icons.add(zoom, forKey: "zoom")
        } else {
            icons.removeAnimation(forKey: "zoom")
        }
        CATransaction.commit()
    }

    // 图标和搜索框立即响应，背景独立遮住正在移动的窗口。
    func fadeSpreadContent(released: Bool) {
        for view in board.subviews where view !== board.backdrop && !view.isHidden {
            guard let layer = view.layer else { continue }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = layer.presentation()?.opacity ?? layer.opacity
            fade.toValue = released ? 0 : 0.48
            fade.duration = released ? 0.11 : 0.13
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = false
            layer.add(fade, forKey: "spreadOpacity")
        }
    }

    func beginSpreadAnimation() {
        fadeSpreadContent(released: false)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let icons = board.pageStrip.layer else { return }
        let shrink = CABasicAnimation(keyPath: "transform")
        shrink.fromValue = NSValue(caTransform3D: icons.presentation()?.transform ?? CATransform3DIdentity)
        shrink.toValue = NSValue(caTransform3D: restingTransform())
        shrink.duration = 0.18
        shrink.timingFunction = CAMediaTimingFunction(name: .easeOut)
        shrink.fillMode = .forwards
        shrink.isRemovedOnCompletion = false
        icons.add(shrink, forKey: "spread")
    }

    @objc func dismiss() {
        guard let window, window.isVisible, !window.isDismissing, !board.isInPanel else { return }
        window.makeFirstResponder(board)
        window.isDismissing = true
        transitionID += 1
        animateVisibility(showing: false, reversing: board.layer?.animation(forKey: "visibility") != nil)
    }

    private func finishDismissal(hideApplication: Bool = true) {
        // AppKit 自动隐藏后 isVisible 可能已经为 false，仍须恢复菜单栏状态。
        guard let options = savedOptions else { return }
        savedOptions = nil
        transitionID += 1
        window.orderOut(nil)
        cancelDesktopReturn()
        window.isDismissing = false
        board.layer?.removeAnimation(forKey: "visibility")
        board.pageStrip.layer?.removeAnimation(forKey: "zoom")
        NSApp.presentationOptions = options
        if board.dragID == nil || board.dragPreview != nil {
            board.reset()
        } else {
            // 跨应用拖动尚未结束，保留拖动源供 AppKit 使用，停止悬停翻页。
            board.stopDragHover()
        }
        if hideApplication && NSApp.isActive { NSApp.hide(nil) }
    }

    func applicationDidResignActive(_ notification: Notification) {
        guard savedOptions != nil, !board.isInPanel else { return }
        window.makeFirstResponder(board)
        // Dock 或 ⌘Tab 已选中目标应用，无需再等待淡出或调用 hide 改变前台。
        finishDismissal(hideApplication: false)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let window, !board.isInPanel else { return false }
        if savedOptions == nil || window.isDismissing { show() }
        else if window.isVisible {
            if ProcessInfo.processInfo.systemUptime - lastShow > 0.25 { dismiss() }
        } else { show() }
        return false
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        // 隐藏后通过 Dock 或 Cmd-Tab 再激活，部分系统不另发 reopen 事件。
        if window != nil && savedOptions == nil && preview == nil && !board.isInPanel { show() }
    }
}

#if GALLERY
try MainActor.assumeIsolated { try renderGallery() }
#else
let app = NSApplication.shared
let delegate = Delegate()
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--preview" {
    delegate.preview = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
}
app.setActivationPolicy(delegate.preview == nil ? .regular : .accessory)
app.delegate = delegate
app.run()
#endif
