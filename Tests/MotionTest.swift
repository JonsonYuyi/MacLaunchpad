// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// 只使用独立测试窗口和首次布局，不发送系统输入事件，不写工作副本。
func checkAnimation(_ delegate: Delegate) {
    let original = delegate.savedOptions ?? NSApp.presentationOptions
    delegate.show()
    checkInitialVisibility(delegate)
    let board = delegate.board!
    let width = board.bounds.width
    func after(_ delay: Double, _ f: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: f)
    }
    func check(_ ok: Bool, _ message: String) {
        if !ok {
            print("FAIL", message)
            print("window visible", delegate.window.isVisible, "dismissing", delegate.window.isDismissing,
                  "active", NSApp.isActive, "page", board.page, "neighbor hidden", board.neighbor.isHidden)
            delegate.dismiss()
            exit(3)
        }
    }
    func position(_ page: PageView) -> CGFloat {
        guard let strip = board.pageStrip.layer?.presentation(), let layer = page.layer?.presentation(),
              !layer.isHidden else { return .infinity }
        return strip.sublayerTransform.m41 + layer.transform.m41
    }
    func waitUntil(_ name: String, _ ready: @escaping () -> Bool, then next: @escaping () -> Void) {
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        func poll() {
            if ready() { next(); return }
            check(ProcessInfo.processInfo.systemUptime < deadline, "timeout waiting for \(name)")
            after(0.03, poll)
        }
        poll()
    }
    func inFront() -> Bool {
        NSApp.isActive && delegate.window.isKeyWindow && delegate.window.isVisible &&
            delegate.savedOptions != nil && !delegate.window.isDismissing
    }
    // 只在当前测试窗口内派发鼠标事件，覆盖拿起图标的入口，不向系统注入输入。
    func mouse(_ type: NSEvent.EventType, _ point: NSPoint) {
        let event = NSEvent.mouseEvent(with: type, location: board.convert(point, to: nil),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: delegate.window.windowNumber, context: nil, eventNumber: 1,
            clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
        delegate.window.sendEvent(event)
    }
    func firstIcon() -> NSPoint {
        let rect = board.grid.iconRect(0, folderRows: board.folderRows)
        return NSPoint(x: rect.midX, y: rect.midY)
    }
    func checkFolderPickup() {
        let originalLayout = board.model
        let originalLaunch = board.launch
        board.launch = { _ in check(false, "released icon launched an application") }
        var sample = Layout()
        let keys = (0..<4).map { "test-app-\($0)" }
        for id in keys { sample.apps[id] = Application(name: id, path: Bundle.main.bundlePath, bundleID: nil) }
        let folder = "test-folder"
        sample.folders[folder] = Folder(name: "拖动测试", pages: [keys])
        sample.pages = [[folder]]
        board.model = sample
        board.reset()
        mouse(.leftMouseDown, firstIcon())
        mouse(.leftMouseUp, firstIcon())
        check(board.folder == folder, "folder did not open")
        let start = firstIcon()
        let lifted = NSPoint(x: start.x + 14, y: start.y + 6)
        mouse(.leftMouseDown, start)
        mouse(.leftMouseDragged, lifted)
        check(board.dragID == keys[0] && board.dragPreview?.superview === board, "no local preview at lift")
        delegate.gestureMode = .openAndClose
        delegate.handleGesture(.spread)
        check(!delegate.window.isDismissing, "spread interrupted icon drag")
        delegate.gestureMode = .off
        after(0.25) {
            check(inFront() && board.folder == folder && board.model == sample, "pickup closed launcher or folder")
            let outside = NSPoint(x: board.shade.plate.minX * 0.2, y: board.bounds.midY)
            mouse(.leftMouseDragged, outside)
            check(board.dragHover == .leave, "did not schedule folder exit")
            waitUntil("leaving folder", { board.folder == nil }) {
                check(inFront() && board.dragID == keys[0] && board.dragPreview != nil, "lost icon leaving folder")
                let target = NSPoint(x: board.bounds.midX, y: board.bounds.midY)
                mouse(.leftMouseDragged, target)
                check(board.dragPreview?.frame.midX == target.x && board.model == sample, "preview lost pointer or saved early")
                mouse(.leftMouseUp, target)
                check(inFront() && board.model.pages == [[folder, keys[0]]], "failed to drop onto main page")
                check(board.dragID == nil && board.dragPreview == nil, "preview survived drop")
                board.undoChange()
                check(board.model == sample, "undo did not restore folder")
                board.showFolder(folder)
                mouse(.leftMouseDown, start)
                mouse(.leftMouseDragged, lifted)
                board.escape()
                mouse(.leftMouseUp, lifted)
                check(inFront() && board.folder == folder && board.dragPreview == nil && board.model == sample,
                      "cancellation closed launcher or changed layout")
                // 不等退出文件夹的计时器触发，快速拖出并松手也只退回主页面。
                mouse(.leftMouseDown, start)
                mouse(.leftMouseDragged, outside)
                mouse(.leftMouseUp, outside)
                check(inFront() && board.folder == nil && board.model.pages == [[folder, keys[0]]],
                      "fast drop did not finish on main page")
                board.undoChange()
                check(board.model == sample && board.hoverTimer == nil, "fast drop left a pending action")
                board.model = originalLayout
                board.launch = originalLaunch
                board.reset()
                print("PASS mouse down, pickup, folder exit, root drop, undo, cancellation and fast drop")
                checkSwitch(dragging: false)
            }
        }
    }
    // 由系统切换前台应用，真实触发失活和再次打开，不直接调用代理回调。
    func checkSwitch(dragging: Bool) {
        guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else {
            check(false, "Finder must be running"); return
        }
        check(inFront(), "launcher did not receive focus")
        if dragging {
            mouse(.leftMouseDown, firstIcon())
            mouse(.leftMouseDragged, NSPoint(x: width - 20, y: board.bounds.midY))
            check(board.dragPreview != nil && board.hoverTimer != nil, "drag hover was not armed")
        }
        NSApp.yieldActivation(to: finder)
        check(finder.activate(from: .current, options: []), "could not switch to Finder")
        waitUntil("Finder activation", { !NSApp.isActive && finder.isActive }) {
            check(!delegate.window.isVisible && !delegate.window.isDismissing, "overlay covered Finder")
            check(delegate.savedOptions == nil && NSApp.presentationOptions == original, "stale presentation options")
            check(board.hoverTimer == nil, "drag hover survived activation change")
            if dragging {
                check(board.dragID == nil && board.dragPreview == nil, "local drag survived switching away")
                mouse(.leftMouseUp, NSPoint(x: width - 20, y: board.bounds.midY))
            }
            after(0.35) {
                check(finder.isActive && !delegate.window.isVisible, "launcher returned without a request")
                if dragging {
                    delegate.gestureMode = .open
                    delegate.handleGesture(.pinch)
                } else {
                    let config = NSWorkspace.OpenConfiguration()
                    config.createsNewApplicationInstance = false
                    NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
                        if let error { print("FAIL opening test app", error); exit(3) }
                    }
                }
                waitUntil("reopening launcher", inFront) {
                    after(0.42) {
                        check(inFront() && board.page == 0, "launcher disappeared after reopening")
                        print("PASS switching to Finder and reopening, drag in progress", dragging)
                        if dragging { checkReopen() } else { checkSwitch(dragging: true) }
                    }
                }
            }
        }
    }
    func checkDismissal() {
        // 与主页面点空白处共用相同的 escape -> hide -> dismiss 路径。
        board.escape()
        check(delegate.window.isVisible && delegate.window.isDismissing, "dismissed synchronously")
        var opacities = [Float]()
        var scales = [CGFloat]()
        for i in 1...22 {
            after(Double(i) / 100) {
                if delegate.window.isVisible,
                   let alpha = board.layer?.presentation()?.opacity,
                   let scale = board.pageStrip.layer?.presentation()?.transform.m11 {
                    opacities.append(alpha)
                    scales.append(scale)
                }
            }
        }
        after(0.44) {
            print("dismiss opacity", opacities.map { Int($0 * 100) }, "scale", scales.map { Int($0 * 1000) })
            check(Set(opacities.filter { $0 > 0 && $0 < 1 }).count >= 3, "missing fade")
            check(zip(opacities, opacities.dropFirst()).allSatisfy { $0 >= $1 }, "opacity flicker")
            check(zip(scales, scales.dropFirst()).allSatisfy { $0 >= $1 }, "zoom reversed")
            check((scales.min() ?? 1) < 0.96, "missing exit zoom")
            check(!delegate.window.isVisible && !delegate.window.isDismissing, "window still visible")
            check(NSApp.presentationOptions == original, "presentation options not restored")
            print("PASS smooth dismissal, menu restoration, slide continuity and stable layer identities")
            checkPinch()
        }
    }
    // 直接派发识别结果。测试版本不注册硬件回调，不写用户手势偏好。
    func checkPinch() {
        let prior = NSWorkspace.shared.frontmostApplication
        delegate.gestureMode = .off
        delegate.handleGesture(.pinch)
        check(!delegate.window.isVisible && delegate.trackpad == nil, "disabled gesture had side effects")
        delegate.gestureMode = .open
        delegate.handleGesture(.pinch)
        waitUntil("pinch from hidden app", inFront) {
            after(0.35) {
                let menu = board.layoutMenu().item(withTitle: L10n.gestures.text)?.submenu
                check(menu?.item(withTitle: GestureMode.open.title)?.state == .on, "gesture selection")
                let beta = menu?.item(withTitle: L10n.externalTrackpad.text)
                check(beta?.state == .off && beta?.action != nil && beta?.target === delegate, "external beta default")
                delegate.externalTrackpad = true
                let enabled = delegate.gestureMenu().submenu
                check(enabled?.item(withTitle: L10n.externalTrackpad.text)?.state == .on &&
                      enabled?.items.last?.title == L10n.externalWaiting.text, "external beta waiting")
                delegate.externalTrackpad = false
                let current = delegate.transitionID
                delegate.handleGesture(.pinch)
                delegate.trackpadEvent(.began)
                delegate.trackpadEvent(.ended)
                check(!delegate.window.collectionBehavior.contains(.stationary), "stationary after cancelled gesture")
                check(inFront() && current == delegate.transitionID, "unexpected repeat or dismissal")
                board.isInPanel = true
                delegate.trackpadEvent(.began)
                delegate.trackpadEvent(.recognized(.spread))
                delegate.trackpadEvent(.ended)
                board.isInPanel = false
                check(inFront() && delegate.desktopReturn == nil, "spread closed a panel")
                checkContextualSpread(prior)
            }
        }
    }
    func checkContextualSpread(_ prior: NSRunningApplication?) {
        let desktop = CommandLine.arguments.contains("--desktop")
        delegate.trackpadEvent(.began)
        let operation = delegate.desktopReturn
        check(delegate.window.collectionBehavior.contains(.stationary), "launcher not pinned during gesture")
        let before = DesktopSnapshot.capture()
        let visible = before.windows.filter { before.visibleDepth($0.value) > 48 }
        if desktop {
            check(!visible.isEmpty && !before.desktopExposed, "desktop test needs ordinary windows")
            check(DesktopReturn.toggleDesktop(), "cannot trigger system Show Desktop")
        }
        delegate.trackpadEvent(.recognized(.spread))
        let hold = CommandLine.arguments.contains("--hold") ? 0.52 : 0.14
        after(hold) {
            check(inFront(), "launcher moved away before release")
            let iconOpacity = board.pageStrip.layer?.presentation()?.opacity ?? 1
            let background = board.layer?.presentation()?.opacity ?? 0
            let moved = DesktopSnapshot.capture().windows
            let sawMovement = visible.contains { id, frame in
                guard let r = moved[id] else { return false }
                return hypot(r.minX - frame.minX, r.minY - frame.minY) > 32
            }
            let released = CACurrentMediaTime()
            var restoreMS: Int?, fadeMS: Int?, iconsGoneMS: Int?
            func elapsedMS() -> Int { Int((CACurrentMediaTime() - released) * 1000) }
            func observe() {
                if operation?.requestedRestore == true && restoreMS == nil { restoreMS = elapsedMS() }
                if delegate.window.isDismissing && fadeMS == nil { fadeMS = elapsedMS() }
                if iconsGoneMS == nil, let opacity = board.pageStrip.layer?.presentation()?.opacity, opacity < 0.03 {
                    iconsGoneMS = elapsedMS()
                }
                if delegate.window.isVisible && elapsedMS() < 1800 { after(0.006, observe) }
            }
            delegate.trackpadEvent(.ended)
            delegate.trackpadEvent(.ended)
            observe()
            waitUntil("contextual spread", { !delegate.window.isVisible && delegate.savedOptions == nil && !NSApp.isActive }) {
                print("SPREAD ms after release: request", restoreMS ?? -1, "icons gone", iconsGoneMS ?? -1,
                      "fade", fadeMS ?? -1, "inactive", elapsedMS())
                check(delegate.desktopReturn == nil && !delegate.window.collectionBehavior.contains(.stationary),
                      "gesture state leaked after dismissal")
                let afterSpread = DesktopSnapshot.capture()
                let returned = visible.allSatisfy { id, frame in
                    guard let current = afterSpread.windows[id] else { return false }
                    return hypot(current.minX - frame.minX, current.minY - frame.minY) < 3
                }
                if desktop && !returned && afterSpread.desktopExposed { DesktopReturn.toggleDesktop() }
                check(returned, "windows not restored after spread")
                check(background == 1 && iconOpacity < 0.90 && iconsGoneMS != nil, "spread did not fade icons independently")
                check(operation?.requestedRestore == desktop && sawMovement == desktop, "wrong decision about toggling Show Desktop")
                if let prior, prior != .current { check(prior.isActive, "frontmost application changed") }
                print("PASS contextual spread, system Show Desktop", desktop, "windows restored", visible.count)
                delegate.gestureMode = .openAndClose
                delegate.handleGesture(.pinch)
                waitUntil("reopen after spread", inFront) {
                    after(0.32) {
                        check(board.pageStrip.layer?.presentation()?.opacity == 1 &&
                              board.search.layer?.animation(forKey: "spreadOpacity") == nil, "stale fade on reopen")
                        delegate.handleGesture(.spread)
                        check(delegate.window.isDismissing, "spread did not trigger dismissal")
                        waitUntil("animated spread", { !delegate.window.isVisible && delegate.savedOptions == nil }) {
                            check(delegate.trackpad == nil, "test opened real trackpad")
                            print("PASS gesture menu, pinch reactivation, spread dismissal, drag and panel guards")
                            do { try checkFolderDrag() }
                            catch { print("FAIL folder drag", error); exit(3) }
                            print("PASS all GUI checks")
                            exit(0)
                        }
                    }
                }
            }
        }
    }
    func checkReopen() {
        delegate.dismiss()
        after(0.10) {
            check(delegate.window.isDismissing, "transition ended too early")
            delegate.show()
            after(0.39) {
                check(delegate.window.isVisible && !delegate.window.isDismissing, "stale completion hid reopened window")
                check(board.layer?.presentation()?.opacity == 1, "reopened window has wrong opacity")
                print("PASS interrupted dismissal and immediate reopen")
                checkDismissal()
            }
        }
    }
    let cases: [(String, CGFloat, Int)] = [
        ("short/rebound", -0.07, 0), ("forward", -0.26, 1),
        ("reverse/rebound", 0.06, 1), ("back", 0.28, 0)
    ]
    func step(_ index: Int) {
        if index == cases.count {
            checkFolderPickup()
            return
        }
        let (name, fraction, expected) = cases[index]
        let startingPage = board.page
        let current = board.activePage
        let other = board.neighbor
        let offset = width * fraction
        let end: CGFloat = startingPage == expected ? 0 : (fraction < 0 ? -width : width)
        let separation = fraction < 0 ? width : -width
        board.beginPan()
        board.motion.drag(by: offset, at: 0, width: width)
        board.pan()
        let firstIDs = current.ids, secondIDs = other.ids
        let firstLayer = current.layer, secondLayer = other.layer
        let order = board.pageStrip.subviews.map(ObjectIdentifier.init)
        func stable() -> Bool {
            return board.pageStrip.subviews.map(ObjectIdentifier.init) == order &&
                firstLayer === current.layer && secondLayer === other.layer &&
                current.ids == firstIDs && other.ids == secondIDs &&
                current.superview === board.pageStrip && other.superview === board.pageStrip
        }
        var samples = [CGFloat]()
        func sample() {
            let x = position(current), y = position(other)
            check(stable(), "\(name): layers or icon contents swapped")
            check(abs(y - x - separation) < 1, "\(name): wrong spacing, x=\(x), y=\(y)")
            check(x >= min(offset,end)-1 && x <= max(offset,end)+1, "\(name): jumped to \(x)")
            if let prev = samples.last {
                check((end < offset ? x - prev : prev - x) <= 1, "\(name): reversed unexpectedly")
            }
            samples.append(x)
        }
        after(0.18) {
            check(abs(position(current)-offset)<1, "\(name): incorrect interactive position")
            sample()
            board.finishPan(at: 0.2)
            check(stable(), "\(name): changed on release")
            check(board.page == expected && board.activePage.ids == board.ids, "\(name): wrong page")
            let animation = board.pageStrip.layer?.animation(forKey: "slide") as? CABasicAnimation
            let start = (animation?.fromValue as? NSValue)?.caTransform3DValue.m41
            check(start.map { abs($0 + current.layer!.transform.m41 - offset) < 1 } == true,
                  "\(name): animation did not start from finger position")
            sample()
            for i in 1...64 { after(Double(i) / 120) { sample() } }
            after(0.56) {
                let intermediate = Set(samples.filter { abs($0-offset) > 1 && abs($0-end) > 1 }.map { Int($0) })
                check(intermediate.count >= 2 && abs(position(board.activePage)) < 1, "\(name): no intermediate positions or incorrect landing")
                print("PASS", name, "samples", samples.count, "old page", Int(samples[0]), "->", Int(samples.last!), "unique intermediate", intermediate.count)
                step(index + 1)
            }
        }
    }
    waitUntil("initial activation", inFront) {
        after(0.5) {
            check(board.pageCount > 1, "requires a layout with at least two pages")
            check(NSApp.currentSystemPresentationOptions.contains([.autoHideMenuBar,.autoHideDock]), "not in presentation mode")
            step(0)
        }
    }
}

private func checkInitialVisibility(_ delegate: Delegate) {
    precondition(NSApp.isActive || (!delegate.window.isVisible && delegate.savedOptions == nil))
}
