// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// 只保留同一次四指操作前后的窗口编号和几何位置。WindowServer 使用左上角坐标。
struct DesktopSnapshot {
    let screens: [CGRect]
    let windows: [CGWindowID: CGRect]

    static func capture() -> Self {
        let screens = NSScreen.screens.compactMap { screen -> CGRect? in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else { return nil }
            return CGDisplayBounds(id)
        }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let rows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        var windows: [CGWindowID: CGRect] = [:]
        for row in rows {
            guard row[kCGWindowLayer as String] as? Int == 0,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let id = row[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 80, rect.height >= 60,
                  (row[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 else { continue }
            windows[id] = rect
        }
        return Self(screens: screens, windows: windows)
    }

    // 本机 27.3.1 的「显示桌面」在边缘留约 12 点。用所有屏幕中最大的可见短边，
    // 避免把跨屏窗口在另一屏上露出的一条边误认为被系统推开。
    func visibleDepth(_ frame: CGRect) -> CGFloat {
        screens.reduce(CGFloat.zero) { best, screen in
            let part = frame.intersection(screen)
            return max(best, min(part.width, part.height))
        }
    }

    var desktopExposed: Bool {
        let depths = windows.values.map(visibleDepth).filter { $0 > 0 }
        return !depths.isEmpty && depths.allSatisfy { $0 <= 22 }
    }
}

// Dock 的指令是开关。只在同一批窗口一致移向屏幕边缘或已经停在边缘时请求一次。
final class DesktopReturn {
    enum Step { case wait, restore, finish }

    private let screens: [CGRect]
    private let original: [CGWindowID: CGRect]
    private var previous: [CGWindowID: CGRect]?
    private var sentAt: TimeInterval?
    var requestedRestore: Bool { sentAt != nil }
    var recognized = false
    var released = false

    init(before: DesktopSnapshot) {
        screens = before.screens
        original = before.windows.filter { before.visibleDepth($0.value) > 48 }
    }

    // 相对于窗口沿移动方向滑出屏幕所需的距离，判断它是否已经明显移向屏幕外。
    // 快速路径只处理单屏。多屏时继续使用所有屏幕上的可见范围判定。
    private func slidingOut(_ frame: CGRect, _ current: CGRect, _ last: CGRect) -> Bool {
        guard screens.count == 1, let screen = screens.first else { return false }
        let dx = current.minX - frame.minX, dy = current.minY - frame.minY
        let horizontal = abs(dx) >= abs(dy)
        let distance: CGFloat
        if horizontal {
            distance = dx < 0 ? frame.maxX - screen.minX : screen.maxX - frame.minX
        } else {
            distance = dy < 0 ? frame.maxY - screen.minY : screen.maxY - frame.minY
        }
        let movement = horizontal ? dx : dy
        let prior = horizontal ? last.minX - frame.minX : last.minY - frame.minY
        return abs(movement) >= max(48, distance * 0.42)
            && movement * prior > 0 && abs(movement) - abs(prior) >= 2
    }

    func step(_ now: DesktopSnapshot, elapsed: TimeInterval) -> Step {
        guard now.screens == screens, !original.isEmpty, elapsed < 1 else { return .finish }
        var movingOut = true, atEdge = true, still = true
        var maxOffset: CGFloat = 0
        for (id, frame) in original {
            guard let current = now.windows[id], current.size == frame.size else { return .finish }
            let delta = hypot(current.minX - frame.minX, current.minY - frame.minY)
            maxOffset = max(maxOffset, delta)
            if sentAt != nil { continue }
            guard let last = previous?[id] else { movingOut = false; still = false; continue }
            let depth = now.visibleDepth(current)
            let edge = depth > 0 && depth <= 22 && delta >= 32
            let steady = hypot(current.minX - last.minX, current.minY - last.minY) <= 1
            if !edge { atEdge = false }
            if !steady { still = false }
            if !(edge && steady) && !slidingOut(frame, current, last) { movingOut = false }
        }
        if let sentAt {
            // 回程末段与背景淡出重叠。若 Dock 尚未响应，则继续遮住移动的窗口。
            let sinceRequest = elapsed - sentAt
            let closingIn = sinceRequest >= 0.135 && maxOffset <= 145
            return maxOffset <= 12 || closingIn || sinceRequest >= 0.40 ? .finish : .wait
        }
        if (maxOffset <= 12 && elapsed >= 0.045) || elapsed >= 0.55 { return .finish }
        previous = now.windows
        guard elapsed >= 0.016 else { return .wait }
        let exposed = atEdge && still && now.desktopExposed
        let newWindow = now.windows.contains { original[$0.key] == nil && now.visibleDepth($0.value) > 48 }
        guard exposed || (movingOut && !still && !newWindow) else { return .wait }
        sentAt = elapsed
        return .restore
    }

    // 与系统的「显示桌面」快捷键相同，发给 Dock 一次。无需模拟按键或修改系统偏好。
    // 参考 https://github.com/asmvik/yabai/blob/master/src/space_manager.c
    private typealias Notify = @convention(c) (CFString, CFTypeRef?) -> Void
    private static let notify: Notify? = {
        guard let process = dlopen(nil, RTLD_LAZY),
              let symbol = dlsym(process, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(symbol, to: Notify.self)
    }()

    @discardableResult static func toggleDesktop() -> Bool {
        guard let notify else { return false }
        notify("com.apple.showdesktop.awake" as CFString, nil)
        return true
    }
}
