// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// 跟手位移与松手后的惯性分开处理，便于用录制或合成的轨迹单独测试。
struct PageMotion {
    private(set) var offset: CGFloat = 0
    private(set) var velocity: CGFloat = 0
    private var time: TimeInterval?
    mutating func begin(at position: CGFloat = 0) {
        offset = position
        velocity = 0
        time = nil
    }
    mutating func drag(by delta: CGFloat, at t: TimeInterval, width: CGFloat) {
        let elapsed = t - (time ?? (t - 1.0/60))
        if elapsed > 0.09 { velocity = 0 }
        let speed = delta / max(0.005, min(0.04, elapsed))
        velocity = min(5500, max(-5500, velocity * 0.55 + speed * 0.45))
        offset = min(width, max(-width, offset + delta))
        time = t
    }
    func shift(at t: TimeInterval, width: CGFloat) -> Int {
        let speed = t - (time ?? t) > 0.10 ? 0 : velocity
        let projected = offset + speed * 0.14
        let threshold = width * 0.17
        guard abs(offset) > 18, abs(projected) >= threshold, offset * projected > 0 else { return 0 }
        return projected < 0 ? 1 : -1
    }
    func visualOffset(page: Int, count: Int, width: CGFloat) -> CGFloat {
        if (page == 0 && offset > 0) || (page == count - 1 && offset < 0) {
            return offset * 0.26 / (1 + 2 * abs(offset) / width)
        }
        return offset
    }
}
