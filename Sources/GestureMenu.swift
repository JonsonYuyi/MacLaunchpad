// SPDX-License-Identifier: GPL-3.0-only
import AppKit

enum GestureMode: Int, CaseIterable {
    case off, open, openAndClose
    static let key = "fourFingerGestureMode"
    static let externalKey = "fourFingerExternalTrackpad"

    var title: String {
        switch self {
        case .off: return L10n.off.text
        case .open: return L10n.pinchOnly.text
        case .openAndClose: return L10n.pinchAndSpread.text
        }
    }
}

extension Delegate: NSMenuDelegate {
    private var gesturesAllowed: Bool {
        gestureMode != .off && !sleeping && !displayAsleep && !sessionInactive
    }

    func gestureMenu() -> NSMenuItem {
        let parent = NSMenuItem(title: L10n.gestures.text, action: nil, keyEquivalent: "")
        let choices = NSMenu(title: parent.title)
        for mode in GestureMode.allCases {
            let item = choices.addItem(withTitle: mode.title, action: #selector(selectGestureMode(_:)), keyEquivalent: "")
            item.target = self
            item.tag = mode.rawValue
            item.state = gestureMode == mode ? .on : .off
        }
        choices.addItem(.separator())
        let beta = choices.addItem(withTitle: L10n.externalTrackpad.text,
                                   action: #selector(toggleExternalTrackpad), keyEquivalent: "")
        beta.target = self
        beta.state = externalTrackpad ? .on : .off
        if externalTrackpad {
            let status = choices.addItem(withTitle: externalStatus, action: nil, keyEquivalent: "")
            status.isEnabled = false
            choices.delegate = self
        }
        parent.submenu = choices
        return parent
    }

    private var externalStatus: String {
        trackpad?.hasExternal == true ? L10n.externalListening.text : L10n.externalWaiting.text
    }

    func menuWillOpen(_ menu: NSMenu) {
        menu.items.last?.title = externalStatus
    }

    @objc private func toggleExternalTrackpad() {
        if externalTrackpad {
            setGestureMode(trackpad?.hasBuiltIn == true ? gestureMode : .off, external: false)
            return
        }
        guard TrackpadInput.canIdentifyExternal else {
            board.tell(L10n.unavailable.text, L10n.externalUnavailable.text)
            return
        }
        let mode = gestureMode == .off ? GestureMode.open : gestureMode
        if gestureMode == .off {
            let explanation = [L10n.externalStart.text, L10n.keepDesktop.text, L10n.gesturePrivacy.text]
                .joined(separator: "\n\n")
            guard board.tell(L10n.enableGestures.text, explanation, confirm: L10n.enable.text) else { return }
        }
        setGestureMode(mode, external: true)
    }

    @objc private func selectGestureMode(_ item: NSMenuItem) {
        guard let mode = GestureMode(rawValue: item.tag), mode != gestureMode else { return }
        if mode != .off {
            let instructions = mode == .open ? L10n.keepDesktop.text : L10n.handleSpread.text
            let explanation = instructions + "\n\n" + L10n.gesturePrivacy.text
            guard board.tell(L10n.enableGestures.text, explanation, confirm: L10n.enable.text) else { return }
        }
        setGestureMode(mode)
    }

    private func setGestureMode(_ mode: GestureMode, external: Bool? = nil) {
        cancelDesktopReturn()
        gestureMode = mode
        externalTrackpad = mode != .off && (external ?? externalTrackpad)
        if mode == .off {
            stopGestures()
        } else if !startGestures() {
            gestureMode = .off
            externalTrackpad = false
            board.tell(L10n.unavailable.text, L10n.noTrackpad.text)
        }
        UserDefaults.standard.set(externalTrackpad, forKey: GestureMode.externalKey)
        UserDefaults.standard.set(gestureMode.rawValue, forKey: GestureMode.key)
        NSApp.mainMenu?.items.first(where: { $0.identifier == Board.layoutMenuID })?.submenu = board.layoutMenu()
    }

    func restoreGestures() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(gestureSessionChanged(_:)), name: name, object: nil)
        }
        if let mode = GestureMode(rawValue: UserDefaults.standard.integer(forKey: GestureMode.key)), mode != .off {
            let external = UserDefaults.standard.bool(forKey: GestureMode.externalKey)
            setGestureMode(mode, external: external && TrackpadInput.canIdentifyExternal)
        }
    }

    @objc private func gestureSessionChanged(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification: sleeping = true
        case NSWorkspace.didWakeNotification: sleeping = false
        case NSWorkspace.screensDidSleepNotification: displayAsleep = true
        case NSWorkspace.screensDidWakeNotification: displayAsleep = false
        case NSWorkspace.sessionDidResignActiveNotification: sessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionInactive = false
        default: return
        }
        guard gesturesAllowed else { stopGestures(); return }
        // 唤醒时给驱动留出时间。后台不弹窗，首次失败后下次从 Dock 打开时重试。
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.startGestures() }
    }

    @discardableResult
    func startGestures() -> Bool {
        guard gesturesAllowed else { return false }
        if let trackpad {
            trackpad.setExternal(externalTrackpad)
        } else {
            trackpad = TrackpadInput(includeExternal: externalTrackpad) { [weak self] event in
                self?.trackpadEvent(event)
            }
        }
        return trackpad != nil
    }

    func stopGestures() {
        cancelDesktopReturn()
        trackpad?.stop()
        trackpad = nil
    }

    func handleGesture(_ gesture: FourFingerGesture) {
        guard gesturesAllowed, !window.isDismissing,
              !board.isInPanel, NSApp.modalWindow == nil, board.pressed == nil, board.dragID == nil,
              NSEvent.pressedMouseButtons == 0 else { return }
        switch gesture {
        case .pinch:
            guard savedOptions == nil, !restoringDesktop else { return }
            // 由启动服务像点击 Dock 一样唤出已有实例。前台激活仍交给原有窗口逻辑。
            if NSApp.isActive { show(); return }
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = false
            config.activates = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { [weak self] _, error in
                guard error != nil else { return }
                DispatchQueue.main.async {
                    guard let self, self.gesturesAllowed, self.savedOptions == nil else { return }
                    self.show()
                }
            }
        case .spread:
            guard NSApp.isActive, window.isVisible, savedOptions != nil else { return }
            if gestureMode == .openAndClose { dismiss(); return }
            guard let pending = desktopReturn, !pending.recognized else { return }
            pending.recognized = true
            beginSpreadAnimation()
        }
    }

    func trackpadEvent(_ event: TrackpadEvent) {
        switch event {
        case .began:
            guard gestureMode == .open, gesturesAllowed, desktopReturn == nil else { return }
            if savedOptions == nil {
                // 桌面已经展开时，这次捏合应交给 macOS 还原窗口。
                restoringDesktop = DesktopSnapshot.capture().desktopExposed
                return
            }
            guard NSApp.isActive, window.isVisible, !window.isDismissing, !board.isInPanel,
                  board.dragID == nil, board.pressed == nil, NSEvent.pressedMouseButtons == 0 else { return }
            window.collectionBehavior.insert(.stationary)
            let pending = DesktopReturn(before: DesktopSnapshot.capture())
            desktopReturn = pending
            // 驱动异常丢失抬指事件时解除临时状态，不能让窗口一直固定。
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self, weak pending] in
                guard let self, let pending, self.desktopReturn === pending, !pending.released else { return }
                self.cancelDesktopReturn()
            }
        case .recognized(let gesture): handleGesture(gesture)
        case .ended:
            restoringDesktop = false
            guard let pending = desktopReturn, !pending.released else { return }
            guard pending.recognized else { cancelDesktopReturn(); return }
            pending.released = true
            fadeSpreadContent(released: true)
            finishSpread(pending, start: CACurrentMediaTime())
        }
    }

    func cancelDesktopReturn() {
        restoringDesktop = false
        guard desktopReturn != nil else { return }
        desktopReturn = nil
        window.collectionBehavior.remove(.stationary)
        board.pageStrip.layer?.removeAnimation(forKey: "spread")
        for view in board.subviews { view.layer?.removeAnimation(forKey: "spreadOpacity") }
    }

    private func finishSpread(_ pending: DesktopReturn, start: TimeInterval) {
        guard desktopReturn === pending else { return }
        guard gesturesAllowed, gestureMode == .open, savedOptions != nil, NSApp.isActive, window.isVisible,
              !window.isDismissing, !board.isInPanel, board.dragID == nil, board.pressed == nil,
              NSEvent.pressedMouseButtons == 0 else { cancelDesktopReturn(); return }
        let elapsed = CACurrentMediaTime() - start
        switch pending.step(.capture(), elapsed: elapsed) {
        case .finish: dismiss(); return
        case .restore:
            guard DesktopReturn.toggleDesktop() else { dismiss(); return }
        case .wait: break
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) { [weak self, weak pending] in
            if let pending { self?.finishSpread(pending, start: start) }
        }
    }
}
