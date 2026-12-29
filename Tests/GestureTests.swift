// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreGraphics

func checkFourFingerGestures() {
    typealias Finger = FourFingerDetector.Finger
    typealias Point = SIMD2<Double>
    let center = Point(0.7, 0.5)
    let shape = [Point(-0.19, -0.31), Point(-0.15, 0.08), Point(0.07, 0.16), Point(0.27, 0.07)]
    func hand(_ scale: Double, _ shift: Point = .zero) -> [Finger] {
        shape.enumerated().map { Finger(id: Int32($0.offset + 1), position: center + $0.element * scale + shift) }
    }
    var detector = FourFingerDetector()
    func send(_ fingers: [Finger], _ time: Double, _ expected: FourFingerGesture? = nil, line: UInt = #line) {
        let actual = detector.update(fingers, at: time)
        precondition(actual == expected, "unexpected gesture at line \(line), time \(time)")
    }
    send(hand(1), 0)
    send(hand(0.92), 0.02)
    send(hand(0.70, Point(0.01, 0.015)).reversed(), 0.08, .pinch)
    send(hand(0.35), 0.11)
    send(Array(hand(0.35).prefix(3)), 0.15)
    send(hand(0.4), 0.17)
    send(hand(1), 0.24)
    send([], 0.25)
    send(hand(0.4), 0.3)
    send(hand(0.8), 0.4, .spread)
    // 无结束帧时，长间隔后要能识别下一个动作。
    send(hand(1), 1)
    send(hand(0.6), 1.1, .pinch)
    send([], 1.2)
    for direction in [Point(1,0), Point(-1,0), Point(0,1), Point(0,-1)] {
        send(hand(1), 0)
        for i in 1...15 { send(hand(1 - Double(i) * 0.008, direction * Double(i) * 0.015), Double(i) / 100) }
        send(hand(0.5), 0.2)
        send([], 0.22)
    }
    for count in 1...3 {
        send(Array(hand(1).prefix(count)), 0)
        send(Array(hand(0.3).prefix(count)), 0.15)
        send([], 0.2)
    }
    send(hand(1) + [Finger(id: 5, position: center)], 0)
    send(hand(1), 0.04)
    send(hand(0.5), 0.1)
    send([], 0.12)
    send(hand(1), 0)
    var swapped = hand(0.5)
    swapped[0] = Finger(id: 8, position: swapped[0].position)
    send(swapped, 0.1)
    send(hand(1), 0.2)
    var onlyThumb = hand(1)
    onlyThumb[0] = Finger(id: 1, position: center)
    send(onlyThumb, 0.3)
    send([], 0.31)
    print("PASS pinch, spread, single trigger, missing release, swipes, 1/2/3/5 contacts and replacement")

    // 只用自建的字节缓冲区测试回调解码，不打开硬件。
    var sequence = TrackpadSequence()
    var events = [TrackpadEvent]()
    func frame(_ scale: Double, at time: Double, state: Int32 = 4) {
        var data = Data(count: 5 * 96)
        data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            for (i, finger) in hand(scale).enumerated() {
                bytes.storeBytes(of: finger.id, toByteOffset: i * 96 + 16, as: Int32.self)
                bytes.storeBytes(of: state, toByteOffset: i * 96 + 20, as: Int32.self)
                bytes.storeBytes(of: Float(finger.position.x / 1.55), toByteOffset: i * 96 + 32, as: Float.self)
                bytes.storeBytes(of: Float(finger.position.y), toByteOffset: i * 96 + 36, as: Float.self)
            }
            bytes.storeBytes(of: Int32(5), toByteOffset: 4 * 96 + 20, as: Int32.self)
            sequence.receive(bytes.baseAddress, count: 5, at: time) { events.append($0) }
        }
    }
    frame(1, at: 1, state: 3)
    frame(0.7, at: 1.08)
    frame(0.4, at: 1.09, state: 5)
    frame(0.4, at: 1.10)
    frame(1, at: 1.2)
    sequence.receive(nil, count: 0, at: 1.3) { events.append($0) }
    sequence.receive(nil, count: -1, at: 1.4) { events.append($0) }
    precondition(events == [.began, .recognized(.pinch), .ended, .began, .recognized(.spread), .ended])
    events.removeAll()
    frame(0.8, at: 2)
    frame(0.8, at: 2.4)
    frame(0.8, at: 2.45, state: 5)
    precondition(events == [.began, .ended, .began, .ended])
    print("PASS synthetic trackpad frames, passive contacts and release")
    checkTrackpadConnections()
    checkDesktopReturn()
}

private func checkDesktopReturn() {
    let screen = CGRect(x: 0, y: 0, width: 1800, height: 1169)
    let frame = CGRect(x: 0, y: 30, width: 900, height: 1000)
    func snapshot(_ x: CGFloat, _ second: CGFloat? = nil) -> DesktopSnapshot {
        var windows: [CGWindowID: CGRect] = [1: frame.offsetBy(dx: x, dy: 0)]
        if let second { windows[2] = frame.offsetBy(dx: second, dy: 0) }
        return DesktopSnapshot(screens: [screen], windows: windows)
    }
    let normal = snapshot(0, 900), exposed = snapshot(-888, 1788)
    precondition(exposed.desktopExposed && !normal.desktopExposed)
    let session = DesktopReturn(before: normal)
    precondition(session.step(snapshot(-545, 1400), elapsed: 0) == .wait)
    precondition(session.step(snapshot(-665, 1500), elapsed: 0.02) == .restore)
    precondition(session.step(exposed, elapsed: 0.04) == .wait)
    precondition(session.step(snapshot(-180, 1061), elapsed: 0.16) == .wait)
    precondition(session.step(snapshot(-121, 1009), elapsed: 0.18) == .finish)
    let edge = DesktopReturn(before: normal)
    precondition(edge.step(exposed, elapsed: 0) == .wait)
    precondition(edge.step(exposed, elapsed: 0.02) == .restore)
    precondition(edge.step(exposed, elapsed: 0.04) == .wait)
    precondition(edge.step(normal, elapsed: 0.3) == .finish)
    let cancelling = DesktopReturn(before: normal)
    precondition(cancelling.step(snapshot(-685, 1510), elapsed: 0) == .wait)
    precondition(cancelling.step(snapshot(-550, 1440), elapsed: 0.02) == .wait)
    precondition(cancelling.step(normal, elapsed: 0.18) == .finish)
    precondition(!cancelling.requestedRestore)
    let unequal = DesktopReturn(before: normal)
    precondition(unequal.step(snapshot(-550, 1400), elapsed: 0) == .wait)
    precondition(unequal.step(snapshot(-640, 1340), elapsed: 0.02) == .wait)
    precondition(unequal.step(snapshot(-675, 1350), elapsed: 0.57) == .finish)
    precondition(!unequal.requestedRestore)
    let small = DesktopReturn(before: normal)
    precondition(small.step(normal, elapsed: 0.05) == .finish)
    precondition(DesktopReturn(before: exposed).step(exposed, elapsed: 0.2) == .finish)
    let mixed = DesktopReturn(before: normal)
    for t in [0.05, 0.15, 0.25] { precondition(mixed.step(snapshot(-888, 900), elapsed: t) == .wait) }
    precondition(mixed.step(snapshot(-888, 900), elapsed: 0.58) == .finish)
    precondition(DesktopReturn(before: normal).step(snapshot(-888), elapsed: 0.3) == .finish)
    let dual = DesktopSnapshot(screens: [screen, screen.offsetBy(dx: 1800, dy: 0)], windows: snapshot(1788).windows)
    precondition(!dual.desktopExposed && DesktopReturn(before: normal).step(dual, elapsed: 0.1) == .finish)
    print("PASS Show Desktop, single restore, short spread, partial motion, changed windows and displays")
}

private func checkTrackpadConnections() {
    final class FakePad: TrackpadConnection {
        var connected = true
        var stopped = false
        let emit: (TrackpadEvent) -> Void
        init(_ emit: @escaping (TrackpadEvent) -> Void) { self.emit = emit }
        func stop() { stopped = true }
    }

    precondition(TrackpadKind.acceptsExternal(family: 128, width: 0, height: 0))
    precondition(TrackpadKind.acceptsExternal(family: 130, width: 0, height: 0))
    precondition(TrackpadKind.acceptsExternal(family: nil, width: 12480, height: 7680))
    precondition(!TrackpadKind.acceptsExternal(family: 112, width: 12480, height: 7680))
    precondition(!TrackpadKind.acceptsExternal(family: nil, width: 0, height: 0))
    precondition(!TrackpadKind.acceptsExternal(family: 999, width: 3000, height: 3000))

    var builtIn: FakePad?, external: FakePad?
    var laptop = true, pluggedIn = false, attempts = 0
    var events: [TrackpadEvent] = []
    let connect: TrackpadInput.Connect = { kind, emit in
        switch kind {
        case .builtIn:
            builtIn = laptop ? FakePad(emit) : nil
            return builtIn
        case .external:
            attempts += 1
            external = pluggedIn ? FakePad(emit) : nil
            return external
        }
    }
    let input = TrackpadInput(includeExternal: false, connect: connect) { events.append($0) }!
    input.refreshExternal()
    precondition(input.hasBuiltIn && !input.hasExternal && attempts == 0)
    input.setExternal(true)
    precondition(!input.hasExternal && attempts == 1)
    pluggedIn = true
    input.refreshExternal()
    input.refreshExternal()
    precondition(input.hasExternal && attempts == 2)
    let old = external!
    builtIn!.emit(.began)
    old.emit(.began)
    old.emit(.recognized(.pinch))
    old.emit(.ended)
    builtIn!.emit(.recognized(.spread))
    builtIn!.emit(.ended)
    precondition(events == [.began, .recognized(.spread), .ended])
    events = []
    old.emit(.began)
    old.connected = false
    pluggedIn = false
    input.refreshExternal()
    precondition(old.stopped && !input.hasExternal && events == [.began, .ended])
    pluggedIn = true
    input.refreshExternal()
    old.emit(.began)
    old.emit(.recognized(.spread))
    external!.emit(.began)
    external!.emit(.recognized(.pinch))
    external!.emit(.ended)
    precondition(events == [.began, .ended, .began, .recognized(.pinch), .ended])
    input.setExternal(false)
    input.refreshExternal()
    precondition(attempts == 4 && external!.stopped && !builtIn!.stopped)
    input.stop()
    precondition(builtIn!.stopped)

    laptop = false
    pluggedIn = false
    precondition(TrackpadInput(includeExternal: false, connect: connect, action: { _ in }) == nil)
    let desktop = TrackpadInput(includeExternal: true, connect: connect) { events.append($0) }!
    precondition(!desktop.hasBuiltIn && !desktop.hasExternal)
    pluggedIn = true
    desktop.refreshExternal()
    precondition(desktop.hasExternal)
    events = []
    external!.emit(.began)
    external!.emit(.recognized(.spread))
    external!.emit(.ended)
    desktop.stop()
    external!.emit(.began)
    desktop.refreshExternal()
    precondition(external!.stopped && !desktop.hasExternal && attempts == 6)
    precondition(events == [.began, .recognized(.spread), .ended])
    print("PASS opt-in, device filtering, dual input, disconnect, stale callbacks, reconnect and external-only Mac")
}
