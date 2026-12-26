// SPDX-License-Identifier: GPL-3.0-only
import AppKit

extension Board {
    private func placement(_ x: CGFloat) -> CATransform3D {
        CATransform3DMakeTranslation(x, 0, 0)
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    private func cancelWheelTimer() {
        wheelEnd?.invalidate()
        wheelEnd = nil
    }

    // 仅在重建内容（如切换文件夹、搜索、收起窗口）时复位整组。
    func endPan() {
        cancelWheelTimer()
        withoutAnimation {
            pageStrip.layer?.removeAnimation(forKey: "slide")
            neighbor.isHidden = true
            activePage.layer?.transform = CATransform3DIdentity
            pageStrip.layer?.sublayerTransform = CATransform3DIdentity
        }
        anchorX = 0
        motion.begin()
        slideEnds = 0
    }

    // 快速反向滑动时，从屏幕上正在显示的位置接手，保留现有的两个页面。
    func beginPan() {
        cancelWheelTimer()
        let strip = pageStrip.layer
        let interrupted = strip?.animation(forKey: "slide") != nil
        let start = interrupted ? (strip?.presentation()?.sublayerTransform.m41 ?? -anchorX) : -anchorX
        withoutAnimation {
            strip?.removeAnimation(forKey: "slide")
            strip?.sublayerTransform = placement(start)
        }
        motion.begin(at: start + anchorX)
        slideEnds = 0
    }

    private func prepareNeighbor(_ target: Int) {
        guard target != page, (0..<pageCount).contains(target) else {
            neighbor.isHidden = true
            return
        }
        let x = anchorX + (target > page ? bounds.width : -bounds.width)
        let pages = lists
        let items = target < pages.count ? pages[target] : []
        let rows = folderRows
        if neighbor.ids != items || neighbor.rows != rows || neighbor.isHidden {
            neighbor.ids = items
            neighbor.rows = rows
            neighbor.needsDisplay = true
        }
        if neighbor.layer?.transform.m41 != x { neighbor.layer?.transform = placement(x) }
        neighbor.isHidden = false
    }

    func pan() {
        let offset = motion.visualOffset(page: page, count: pageCount, width: bounds.width)
        withoutAnimation {
            if offset != 0 { prepareNeighbor(page + (offset < 0 ? 1 : -1)) }
            pageStrip.layer?.sublayerTransform = placement(offset - anchorX)
        }
    }

    // 拖动、回弹和翻页只改变父层的 sublayerTransform。松手时不重新挂载视图、
    // 不交换图标内容，也不把任何页面移回中心。两页共用一条时间曲线。
    func go(_ target: Int) {
        cancelWheelTimer()
        let valid = target != page && (0..<pageCount).contains(target)
        guard let strip = pageStrip.layer else { return }
        let interrupted = strip.animation(forKey: "slide") != nil
        if !valid && motion.offset == 0 && interrupted { return }
        let start = interrupted ? (strip.presentation()?.sublayerTransform.m41 ?? strip.sublayerTransform.m41)
                                : strip.sublayerTransform.m41
        let follow = abs(start + anchorX) > 0.5
        let speed = abs(motion.velocity)
        motion.begin()

        withoutAnimation {
            if valid {
                prepareNeighbor(target)
                if selected != nil {
                    selected = nil
                    activePage.needsDisplay = true
                }
                anchorX += target > page ? bounds.width : -bounds.width
                page = target
                swap(&activePage, &neighbor)
                updateIndicators()
            }
            let end = -anchorX
            strip.sublayerTransform = placement(end)
            let remaining = abs(end - start)
            guard remaining > 0.5, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
                strip.removeAnimation(forKey: "slide")
                slideEnds = 0
                return
            }
            let distance = min(1, remaining / bounds.width)
            let duration = follow ? Double(max(0.25, min(0.48, 0.31 + 0.19 * distance - speed / 90000))) : 0.41
            let animation = CABasicAnimation(keyPath: "sublayerTransform")
            animation.fromValue = NSValue(caTransform3D: placement(start))
            animation.toValue = NSValue(caTransform3D: placement(end))
            animation.duration = duration
            animation.timingFunction = follow ? CAMediaTimingFunction(controlPoints: 0.24, 0.59, 0.30, 1)
                                              : CAMediaTimingFunction(controlPoints: 0.25, 0.07, 0.20, 1)
            slideEnds = CACurrentMediaTime() + duration
            strip.add(animation, forKey: "slide")
        }
    }

    func finishPan(at time: TimeInterval) {
        go(page + motion.shift(at: time, width: bounds.width))
    }

    override func scrollWheel(with event: NSEvent) {
        guard event.momentumPhase.isEmpty, !isInPanel else { return }
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY
        if !event.hasPreciseScrollingDeltas {
            let delta = abs(x) > abs(y) ? x : y
            if event.timestamp - lastWheel > 0.32 && abs(delta) > 0.1 {
                go(page + (delta < 0 ? 1 : -1))
                lastWheel = event.timestamp
            }
            return
        }
        if event.phase.contains(.mayBegin) { return }
        if event.phase.contains(.began) || (event.phase.isEmpty && wheelEnd == nil) { beginPan() }
        if event.phase.contains(.cancelled) { go(page); return }
        if event.phase.contains(.ended) { finishPan(at: event.timestamp); return }
        let delta = event.phase.isEmpty && abs(y) > abs(x) ? y : x
        if delta != 0 {
            motion.drag(by: delta, at: event.timestamp, width: bounds.width)
            pan()
        }
        if event.phase.isEmpty {
            wheelEnd?.invalidate()
            let time = event.timestamp
            wheelEnd = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: false) { [weak self] _ in
                self?.finishPan(at: time)
            }
        }
    }
}
