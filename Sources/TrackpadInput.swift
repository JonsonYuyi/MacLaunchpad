// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import os

// MultitouchSupport 是非公开接口。只有主动启用手势才加载，并在运行时检查所需符号。
// 触点布局及接口签名参考 https://github.com/zxing258974/Launchpad/tree/main/Sources/CMultitouch
private typealias Device = UnsafeRawPointer
private typealias FrameCallback = @convention(c) (Device?, UnsafeRawPointer?, Int32, Double, Int32) -> Void

private struct TrackpadAPI {
    typealias List = @convention(c) () -> Unmanaged<CFArray>?
    typealias IsBuiltIn = @convention(c) (Device) -> Bool
    typealias SetCallback = @convention(c) (Device, FrameCallback) -> Void
    typealias Start = @convention(c) (Device, Int32) -> Int32
    typealias Stop = @convention(c) (Device) -> Int32
    let list: List
    let builtIn: IsBuiltIn
    let register, unregister: SetCallback
    let start: Start
    let stop: Stop

    static let shared = TrackpadAPI()
    private init?() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let library = dlopen(path, RTLD_LOCAL | RTLD_LAZY) else { return nil }
        func resolve<T>(_ name: String) -> T? {
            guard let symbol = dlsym(library, name) else { return nil }
            return unsafeBitCast(symbol, to: T.self)
        }
        guard let list: List = resolve("MTDeviceCreateList"),
              let builtIn: IsBuiltIn = resolve("MTDeviceIsBuiltIn"),
              let register: SetCallback = resolve("MTRegisterContactFrameCallback"),
              let unregister: SetCallback = resolve("MTUnregisterContactFrameCallback"),
              let start: Start = resolve("MTDeviceStart"),
              let stop: Stop = resolve("MTDeviceStop") else { return nil }
        self.list = list
        self.builtIn = builtIn
        self.register = register
        self.unregister = unregister
        self.start = start
        self.stop = stop
    }
}

enum TrackpadEvent: Equatable {
    case began, recognized(FourFingerGesture), ended
}

struct TrackpadSequence {
    private var detector = FourFingerDetector()
    private var inContact = false
    private var lastTime: Double?

    // 在四指刚落下时固定启动台。系统仍可能在识别出张开后调整窗口，等抬指再决定是否恢复。
    mutating func receive(_ buffer: UnsafeRawPointer?, count: Int32, at time: Double, send: (TrackpadEvent) -> Void) {
        if let lastTime, time - lastTime > 0.3 || time < lastTime {
            if inContact { send(.ended) }
            self = Self()
        }
        lastTime = time
        let active = Self.activeCount(buffer, count: count, at: time)
        if active == 4 && !inContact {
            inContact = true
            send(.began)
        } else if active < 4 && inContact {
            inContact = false
            send(.ended)
        }
        guard active == 4, let buffer else {
            detector.updateContactCount(active, at: time)
            return
        }
        if let gesture = detector.readFour(buffer, count: count, at: time) {
            send(.recognized(gesture))
        }
    }

    // arm64 的 MTTouch 每项 96 字节。只在回调内读取接触状态、编号和归一化位置。
    private static func activeCount(_ buffer: UnsafeRawPointer?, count: Int32, at time: Double) -> Int {
        guard let buffer, (1...16).contains(count), time.isFinite else { return 0 }
        // 单指移动指针、双指滚动等常见帧不必读取位置，也无需分配数组。
        var active = 0
        for i in 0..<Int(count) {
            let state = buffer.loadUnaligned(fromByteOffset: i * 96 + 20, as: Int32.self)
            if state == 3 || state == 4 { active += 1 }
        }
        return active
    }
}

private extension FourFingerDetector {
    mutating func readFour(_ buffer: UnsafeRawPointer, count: Int32, at time: Double) -> FourFingerGesture? {
        var fingers = [Finger]()
        fingers.reserveCapacity(4)
        for i in 0..<Int(count) {
            let touch = buffer.advanced(by: i * 96)
            let state = touch.loadUnaligned(fromByteOffset: 20, as: Int32.self)
            guard state == 3 || state == 4 else { continue }
            let id = touch.loadUnaligned(fromByteOffset: 16, as: Int32.self)
            let x = Double(touch.loadUnaligned(fromByteOffset: 32, as: Float.self))
            let y = Double(touch.loadUnaligned(fromByteOffset: 36, as: Float.self))
            guard (-0.05...1.05).contains(x), (-0.05...1.05).contains(y) else {
                self = Self()
                return nil
            }
            fingers.append(Finger(id: id, position: SIMD2(x * 1.55, y)))
        }
        return update(fingers, at: time)
    }
}

// 仅在内建触控板上注册一个回调。系统线程只做识别，触点坐标不进入 AppKit。
final class TrackpadInput {
    private struct Session {
        var sequence = TrackpadSequence()
        let send: (TrackpadEvent) -> Void
    }
    private static let session = OSAllocatedUnfairLock<Session?>(uncheckedState: nil)
    private static let frame: FrameCallback = { _, buffer, count, time, _ in
        session.withLockUnchecked { current in
            guard let send = current?.send else { return }
            current?.sequence.receive(buffer, count: count, at: time, send: send)
        }
    }
    private let api: TrackpadAPI
    private let devices: CFArray  // 保持设备对象有效，直到注销回调
    private let device: Device
    private var running = false

    init?(action: @escaping (TrackpadEvent) -> Void) {
        guard let api = TrackpadAPI.shared, let list = api.list()?.takeRetainedValue(),
              let pad = (0..<CFArrayGetCount(list)).compactMap({ CFArrayGetValueAtIndex(list, $0) })
                .first(where: api.builtIn) else { return nil }
        self.api = api
        devices = list
        device = pad
        Self.session.withLockUnchecked { current in
            current = Session { [weak self] event in
                let detected = ProcessInfo.processInfo.systemUptime
                DispatchQueue.main.async { [weak self] in
                    guard self?.running == true else { return }
                    if event == .ended || ProcessInfo.processInfo.systemUptime - detected < 0.5 { action(event) }
                }
            }
        }
        api.register(device, Self.frame)
        guard api.start(device, 0) == 0 else {
            api.unregister(device, Self.frame)
            Self.session.withLockUnchecked { $0 = nil }
            return nil
        }
        running = true
    }

    func stop() {
        guard running else { return }
        running = false
        Self.session.withLockUnchecked { $0 = nil }
        api.unregister(device, Self.frame)
        _ = api.stop(device)
    }

    deinit { stop() }
}
