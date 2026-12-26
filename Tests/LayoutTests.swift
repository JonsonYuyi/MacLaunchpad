// SPDX-License-Identifier: GPL-3.0-only
import Foundation

@main
enum LayoutTests {
    static func main() throws {
        try checkLocalizations()
        checkFourFingerGestures()
        var motion = PageMotion()
        motion.drag(by: -60, at: 0, width: 1800)
        precondition(motion.visualOffset(page: 0, count: 2, width: 1800) == -60)
        precondition(motion.shift(at: 0.2, width: 1800) == 0) // 停住后松手，短距离回弹
        motion.drag(by: -330, at: 0.3, width: 1800)
        precondition(motion.shift(at: 0.5, width: 1800) == 1)
        motion.begin()
        for i in 0..<8 { motion.drag(by: 30, at: Double(i) / 120, width: 1800) }
        precondition(motion.shift(at: 0.06, width: 1800) == -1) // 快速轻扫
        precondition(motion.visualOffset(page: 0, count: 2, width: 1800) < motion.offset * 0.3)
        print("PASS direct tracking, snap back, distance, velocity, edge resistance")
        var l = Layout()
        for i in 0..<76 {
            let id = String(i)
            l.apps[id] = Application(name: "测试\(i)", path: "/Applications/Demo\(i).app", bundleID: nil)
            l.append(id)
        }
        try l.check()
        precondition(l.pages.map(\.count) == [35, 35, 6])
        precondition(l.move("0", .insert(Location(folder: nil, page: 0, index: 3))))
        precondition(l.pages[0].prefix(3) == ["1","2","0"])
        precondition(l.move("75", .insert(Location(folder: nil, page: 0, index: 0))))
        precondition(l.pages[1][0] == "34" && l.pages[2][0] == "69")
        precondition(l.move("1", .merge("2")))
        let f = l.folders.keys.first!
        for i in 3...37 { precondition(l.move(String(i), .merge(f))) }
        precondition(l.folders[f]!.pages.map(\.count) == [35, 2])
        precondition(!l.move(f, .merge("0")))
        precondition(!l.move(f, .insert(Location(folder: f, page: 0, index: 0))))
        precondition(l.move("37", .insert(Location(folder: f, page: 0, index: 0))))
        precondition(l.folders[f]!.pages[0][0] == "37")
        precondition(l.move("1", .insert(Location(folder: nil, page: l.pages.count, index: 0))))
        try l.check()
        l.unpack(f)
        try l.check()
        precondition(l.folders.isEmpty && l.visibleApps.count == 76)
        l.move("3", .merge("1"))
        l.hide("1")
        precondition(l.folders.isEmpty && !l.visibleApps.contains("1"))
        l.restore("1")
        precondition(l.matches("测试1").first != nil && l.matches("dEmO75") == ["75"])
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = Store(directory: temp)
        try store.save(l)
        let copy = try store.load()
        precondition(copy == l)
        try FileManager.default.removeItem(at: temp)
        var bad = l
        bad.pages[0].append("3")
        precondition((try? bad.check()) == nil)
        for _ in 0..<1000 {
            let id = l.visibleApps.randomElement()!
            switch Int.random(in: 0..<6) {
            case 0: l.move(id, .merge(l.pages.flatMap { $0 }.randomElement()!))
            case 1: l.hide(id); l.restore(id)
            case 2: if let f = l.folders.keys.randomElement() { l.unpack(f) }
            default: l.move(id, .insert(Location(folder: nil, page: Int.random(in: 0...l.pages.count), index: Int.random(in: 0...35))))
            }
            try l.check()
            precondition(l.visibleApps.count == 76)
        }
        print("PASS layout, search, persistence, invalid input, 1000 randomized edits")
        if CommandLine.arguments.contains("--native") {
            let layout = try LaunchpadImporter.read()
            print("Import:", layout.pages.map(\.count), layout.folders.count, layout.apps.count, "available:", layout.apps.values.filter { Catalog.exists($0.url) }.count)
            var updated = layout
            Catalog.sync(&updated, scanned: Catalog.scan())
            try updated.check()
            precondition(updated == layout)
            print("PASS read-only import and rescan")
        }
    }
}
