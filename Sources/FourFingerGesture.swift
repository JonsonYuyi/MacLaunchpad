// SPDX-License-Identifier: GPL-3.0-only
import Foundation

enum FourFingerGesture { case pinch, spread }

// 坐标以触控板高度为单位。只保留本次动作的起点，不记录移动轨迹。
struct FourFingerDetector {
    struct Finger {
        let id: Int32
        let position: SIMD2<Double>
    }

    private struct Start {
        let fingers: [Finger]
        let center: SIMD2<Double>
        let radius: Double
        let time: Double
    }
    private var start: Start?
    private var lastTime: Double?
    private var locked = false

    mutating func updateContactCount(_ count: Int, at time: Double) {
        // 结束帧可能在睡眠或切换设备时丢失。连续触摸时直到全抬起才允许再次触发。
        if let lastTime, time - lastTime > 0.3 || time < lastTime { self = Self() }
        lastTime = time
        if count == 0 { self = Self(); return }
        if count > 4 { locked = true }
        if count != 4 { start = nil }
    }

    mutating func update(_ fingers: [Finger], at time: Double) -> FourFingerGesture? {
        updateContactCount(fingers.count, at: time)
        guard !locked, fingers.count == 4 else { return nil }

        let ordered = fingers.sorted { $0.id < $1.id }
        guard zip(ordered, ordered.dropFirst()).allSatisfy({ $0.id != $1.id }) else {
            start = nil
            return nil
        }
        let center = ordered.reduce(SIMD2<Double>.zero) { $0 + $1.position } / 4
        let radius = sqrt(ordered.reduce(0.0) { sum, finger in
            let delta = finger.position - center
            return sum + (delta * delta).sum()
        } / 4)
        guard let origin = start, zip(origin.fingers, ordered).allSatisfy({ $0.id == $1.id }) else {
            start = Start(fingers: ordered, center: center, radius: radius, time: time)
            return nil
        }

        // 切换桌面和调度中心时四指基本同向移动。已经开始轻扫就忽略抬手时的收拢。
        let travel = center - origin.center
        let drift = hypot(travel.x, travel.y)
        let change = radius - origin.radius
        if drift > 0.09 && drift > abs(change) * 1.5 { locked = true; start = nil; return nil }
        guard time - origin.time >= 0.025,
              abs(change) >= max(0.045, origin.radius * 0.18),
              drift <= abs(change) * 1.2 + 0.012 else { return nil }

        // 排除一根手指挪动或接触位置突跳，至少两根手指要沿半径做同一类动作。
        var moving = 0
        for (first, now) in zip(origin.fingers, ordered) {
            let radial = first.position - origin.center
            let dot = ((now.position - first.position) * radial).sum()
            if (change > 0 ? dot : -dot) > 0.015 * hypot(radial.x, radial.y) { moving += 1 }
        }
        guard moving >= 2 else { return nil }
        locked = true
        start = nil
        return change < 0 ? .pinch : .spread
    }
}
