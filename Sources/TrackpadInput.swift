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
    typealias Family = @convention(c) (Device, UnsafeMutablePointer<Int32>) -> Int32
    typealias Surface = @convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    typealias Identifier = @convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32
    typealias IsRunning = @convention(c) (Device) -> Bool
    typealias SetCallback = @convention(c) (Device, FrameCallback) -> Void
    typealias Start = @convention(c) (Device, Int32) -> Int32
    typealias Stop = @convention(c) (Device) -> Int32
    let list: List
    let builtIn: IsBuiltIn
    let family: Family?
    let surface: Surface?
    let identifier: Identifier?
    let isRunning: IsRunning?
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
        family = resolve("MTDeviceGetFamilyID")
        surface = resolve("MTDeviceGetSensorSurfaceDimensions")
        identifier = resolve("MTDeviceGetDeviceID")
        isRunning = resolve("MTDeviceIsRunning")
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

enum TrackpadKind {
    case builtIn, external

    // Magic Trackpad 的已知系列。未知型号只尝试宽大的横向触控面，过滤鼠标和遥控器。
    static func acceptsExternal(family: Int32?, width: Int32, height: Int32) -> Bool {
        switch family {
        case 128, 129, 130: return true
        case 112, 113, 218: return false
        default: return width >= 9000 && height >= 6000 && width > height
        }
    }
}

private extension TrackpadAPI {
    func matches(_ device: Device, kind: TrackpadKind) -> Bool {
        if builtIn(device) { return kind == .builtIn }
        guard kind == .external else { return false }
        var code: Int32 = 0, width: Int32 = 0, height: Int32 = 0
        let familyID = family?(device, &code) == 0 ? code : nil
        if surface?(device, &width, &height) != 0 { width = 0; height = 0 }
        return TrackpadKind.acceptsExternal(family: familyID, width: width, height: height)
    }

    func deviceID(_ device: Device) -> UInt64? {
        var id: UInt64 = 0
        guard identifier?(device, &id) == 0, id != 0 else { return nil }
        return id
    }
}

protocol TrackpadConnection: AnyObject {
    var connected: Bool { get }
    func stop()
}

// 每种设备最多注册一块。不同回调独立解码，触点编号或时间戳不会跨设备混用。
private final class TouchDevice: TrackpadConnection {
    private struct Session {
        var sequence = TrackpadSequence()
        let send: (TrackpadEvent) -> Void
    }
    private typealias Slot = OSAllocatedUnfairLock<Session?>
    private static let builtIn = Slot(uncheckedState: nil)
    private static let external = Slot(uncheckedState: nil)
    private static let builtInFrame: FrameCallback = { _, buffer, count, time, _ in
        receive(builtIn, buffer, count, time)
    }
    private static let externalFrame: FrameCallback = { _, buffer, count, time, _ in
        receive(external, buffer, count, time)
    }
    private static func receive(_ slot: Slot, _ buffer: UnsafeRawPointer?, _ count: Int32, _ time: Double) {
        slot.withLockUnchecked { current in
            guard let send = current?.send else { return }
            current?.sequence.receive(buffer, count: count, at: time, send: send)
        }
    }

    private let api: TrackpadAPI
    private let devices: CFArray  // 保持设备对象有效，直到注销回调
    private let device: Device
    private let slot: Slot
    private let callback: FrameCallback
    private let id: UInt64?
    private var running = false

    init?(kind: TrackpadKind, action: @escaping (TrackpadEvent) -> Void) {
        guard let api = TrackpadAPI.shared, let list = api.list()?.takeRetainedValue(),
              let pad = (0..<CFArrayGetCount(list)).compactMap({ CFArrayGetValueAtIndex(list, $0) })
                .first(where: { api.matches($0, kind: kind) }) else { return nil }
        self.api = api
        devices = list
        device = pad
        slot = kind == .builtIn ? Self.builtIn : Self.external
        callback = kind == .builtIn ? Self.builtInFrame : Self.externalFrame
        id = kind == .external ? api.deviceID(pad) : nil
        slot.withLockUnchecked { current in
            current = Session { [weak self] event in
                let detected = ProcessInfo.processInfo.systemUptime
                DispatchQueue.main.async { [weak self] in
                    guard self?.running == true else { return }
                    if event == .ended || ProcessInfo.processInfo.systemUptime - detected < 0.5 { action(event) }
                }
            }
        }
        api.register(device, callback)
        guard api.start(device, 0) == 0 else {
            api.unregister(device, callback)
            slot.withLockUnchecked { $0 = nil }
            return nil
        }
        running = true
    }

    var connected: Bool {
        guard running, api.isRunning?(device) != false else { return false }
        guard let id, let list = api.list()?.takeRetainedValue() else { return true }
        return (0..<CFArrayGetCount(list)).contains { index in
            guard let pad = CFArrayGetValueAtIndex(list, index) else { return false }
            return api.deviceID(pad) == id
        }
    }

    func stop() {
        guard running else { return }
        running = false
        slot.withLockUnchecked { $0 = nil }
        api.unregister(device, callback)
        _ = api.stop(device)
    }

    deinit { stop() }
}

// 主线程管理连接。只在用户勾选后等待外接设备，蓝牙断开后可以重新连接。
final class TrackpadInput {
    typealias Connect = (TrackpadKind, @escaping (TrackpadEvent) -> Void) -> TrackpadConnection?
    private let connect: Connect
    private let action: (TrackpadEvent) -> Void
    private var builtIn: TrackpadConnection?
    private var external: TrackpadConnection?
    private var timer: Timer?
    private var owner: TrackpadKind?
    private var beganAt = 0.0
    private var generation = 0
    var hasExternal: Bool { external != nil }
    var hasBuiltIn: Bool { builtIn != nil }

    static var canIdentifyExternal: Bool {
        guard let api = TrackpadAPI.shared else { return false }
        return api.family != nil || api.surface != nil
    }

    convenience init?(includeExternal: Bool, action: @escaping (TrackpadEvent) -> Void) {
        guard TrackpadAPI.shared != nil else { return nil }
        self.init(includeExternal: includeExternal, connect: TouchDevice.init, action: action)
    }

    init?(includeExternal: Bool, connect: @escaping Connect, action: @escaping (TrackpadEvent) -> Void) {
        self.connect = connect
        self.action = action
        builtIn = connect(.builtIn) { [weak self] in self?.receive($0, from: .builtIn) }
        guard hasBuiltIn || includeExternal else { return nil }
        setExternal(includeExternal)
    }

    func setExternal(_ enabled: Bool) {
        guard enabled != (timer != nil) else { return }
        if enabled {
            let timer = Timer(timeInterval: 4, repeats: true) { [weak self] _ in self?.refreshExternal() }
            timer.tolerance = 0.6
            self.timer = timer
            refreshExternal()
            RunLoop.main.add(timer, forMode: .common)
        } else {
            timer?.invalidate()
            timer = nil
            disconnectExternal()
        }
    }

    func refreshExternal() {
        guard timer != nil, external?.connected != true else { return }
        disconnectExternal()
        external = connect(.external) { [weak self, generation] event in
            guard let self, self.generation == generation else { return }
            self.receive(event, from: .external)
        }
    }

    private func disconnectExternal() {
        generation += 1
        external?.stop()
        external = nil
        if owner == .external { receive(.ended, from: .external) }
    }

    // 从四指落下到抬起，只由同一块触控板控制窗口。
    private func receive(_ event: TrackpadEvent, from kind: TrackpadKind) {
        if event == .began {
            let now = ProcessInfo.processInfo.systemUptime
            // 与窗口保护超时一致，避免某块设备丢失抬指帧后永久占用手势。
            if owner != nil && now - beganAt > 4 {
                owner = nil
                action(.ended)
            }
            guard owner == nil else { return }
            owner = kind
            beganAt = now
        }
        guard owner == kind else { return }
        if event == .ended { owner = nil }
        action(event)
    }

    func stop() {
        owner = nil
        setExternal(false)
        builtIn?.stop()
        builtIn = nil
    }

    deinit { stop() }
}
