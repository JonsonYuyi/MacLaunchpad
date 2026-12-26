// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SQLite3

enum LaunchpadImporter {
    private struct Item {
        let index: Int, type: Int
        let name: String?, identifier: String?, bookmark: Data?
        var key: String { "native-\(index)" }
    }

    static var databaseURL: URL {
        FileManager.default.temporaryDirectory.deletingLastPathComponent()
            .appendingPathComponent("0/com.apple.dock.launchpad/db/db")
    }

    // 已移走的应用可能仍有系统缓存缩略图。只读图标，不恢复或启动已移到废纸篓的文件。
    static func cachedIcon(_ id: String, app: Application) -> NSImage? {
        guard id.hasPrefix("native-"), let number = Int64(id.dropFirst(7)) else { return nil }
        var db: OpaquePointer?, query: OpaquePointer?
        defer { sqlite3_finalize(query); sqlite3_close(db) }
        let sql = "SELECT a.bundleid, c.image_data FROM image_cache c JOIN apps a ON c.item_id=a.item_id WHERE c.item_id=?"
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK,
              sqlite3_bind_int64(query, 1, number) == SQLITE_OK,
              sqlite3_step(query) == SQLITE_ROW, let bundle = sqlite3_column_text(query, 0),
              String(cString: bundle) == app.bundleID, let data = sqlite3_column_blob(query, 1) else { return nil }
        return NSImage(data: Data(bytes: data, count: Int(sqlite3_column_bytes(query, 1))))
    }

    // 只读连接会连同 WAL 中尚未合并的更新一起读到。绝不直接修改 Dock 的表。
    static func read(database: URL? = nil) throws -> Layout {
        let url = database ?? databaseURL
        var db: OpaquePointer?
        let status = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(db) }
        guard status == SQLITE_OK else { throw LayoutError.noDatabase }
        sqlite3_busy_timeout(db, 1000)
        let query = """
        SELECT i.rowid, i.type, i.parent_id, i.uuid, COALESCE(a.title,g.title), a.bundleid, a.bookmark
        FROM items i LEFT JOIN apps a ON a.item_id=i.rowid LEFT JOIN groups g ON g.item_id=i.rowid
        ORDER BY i.parent_id, i.ordering, i.rowid
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK else { throw LayoutError.noDatabase }
        defer { sqlite3_finalize(statement) }
        func string(_ col: Int32) -> String? { sqlite3_column_text(statement, col).map { String(cString: $0) } }
        func int(_ col: Int32) -> Int { Int(sqlite3_column_int64(statement, col)) }
        var children: [Int: [Item]] = [:], root: Int?
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw LayoutError.invalid }
            if string(3) == "ROOTPAGE" { root = int(0) }
            let data = sqlite3_column_blob(statement, 6).map { Data(bytes: $0, count: Int(sqlite3_column_bytes(statement, 6))) }
            let item = Item(index: int(0), type: int(1), name: string(4), identifier: string(5), bookmark: data)
            children[int(2), default: []].append(item)
        }
        guard let root else { throw LayoutError.noDatabase }
        var layout = Layout()
        func pages(_ parent: Int, allowFolders: Bool) -> [[String]] {
            var output = [[String]]()
            for page in children[parent, default: []] where page.type == 3 {
                var row = [String]()
                for item in children[page.index, default: []] {
                    if item.type == 2 && allowFolders {
                        let inside = pages(item.index, allowFolders: false)
                        if inside.isEmpty { continue }
                        layout.folders[item.key] = Folder(name: item.name ?? L10n.folder.text, pages: inside)
                    } else if item.type == 4 {
                        var stale = false
                        var resolved = item.bookmark.flatMap {
                            try? URL(resolvingBookmarkData: $0, options: [.withoutUI, .withoutMounting],
                                     relativeTo: nil, bookmarkDataIsStale: &stale)
                        }
                        if !Catalog.exists(resolved) { resolved = Catalog.find(item.identifier) }
                        let label = item.name ?? resolved?.deletingPathExtension().lastPathComponent ?? item.identifier ?? L10n.unknownApp.text
                        layout.apps[item.key] = Application(name: label, path: resolved?.path, bundleID: item.identifier)
                    } else { continue }
                    row.append(item.key)
                }
                if !row.isEmpty { output += row.paged() }
            }
            return output
        }
        layout.pages = pages(root, allowFolders: true)
        guard !layout.apps.isEmpty else { throw LayoutError.noApps }
        layout.knownPaths = Set(Catalog.scan().compactMap(\.path))
        try layout.check()
        return layout
    }
}

enum Catalog {
    static var roots: [URL] {
        [URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/System/Applications"),
         FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
         URL(fileURLWithPath: "/System/Library/CoreServices/Applications")]
    }
    static func exists(_ url: URL?) -> Bool {
        guard let url, url.isFileURL, !url.pathComponents.contains(".Trash"), !url.pathComponents.contains(".Trashes"), url.pathExtension.lowercased() == "app" else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }
    static func find(_ identifier: String?) -> URL? {
        guard let identifier, !identifier.isEmpty else { return nil }
        let result = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
        guard exists(result), let result, !result.path.hasPrefix("/Volumes/") else { return nil }
        return result
    }

    static func application(_ url: URL, includeHelpers: Bool = false) -> Application? {
        guard exists(url), let bundle = Bundle(url: url), bundle.bundleIdentifier != Bundle.main.bundleIdentifier || bundle.bundleIdentifier == nil,
              bundle.bundleIdentifier != "com.apple.launchpad.launcher", bundle.executableURL != nil else { return nil }
        if !includeHelpers && (["LSBackgroundOnly","LSUIElement"].contains { key in
            (bundle.infoDictionary?[key] as? NSNumber)?.boolValue == true || (bundle.infoDictionary?[key] as? String) == "1"
        }) { return nil }
        let display = FileManager.default.displayName(atPath: url.path)
        let name = display.lowercased().hasSuffix(".app") ? String(display.dropLast(4)) : display
        return Application(name: name, path: url.path, bundleID: bundle.bundleIdentifier)
    }

    static func scan() -> [Application] {
        var apps: [Application] = []
        func visit(_ folder: URL, level: Int) {
            let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
            guard let children = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles) else { return }
            for url in children {
                if url.pathExtension.lowercased() == "app" {
                    if let app = application(url) { apps.append(app) }
                } else if level < 2, let file = try? url.resourceValues(forKeys: keys),
                          file.isDirectory == true, file.isSymbolicLink != true, file.isPackage != true {
                    visit(url, level: level + 1)
                }
            }
        }
        for root in roots { visit(root, level: 0) }
        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func fresh() -> Layout {
        var result = Layout()
        sync(&result, scanned: scan())
        return result
    }

    static func sync(_ layout: inout Layout, scanned: [Application]) {
        for (key, app) in layout.apps where !exists(app.url) {
            if let url = find(app.bundleID) { layout.apps[key]?.path = url.path }
        }
        for app in scanned {
            guard let path = app.path else { continue }
            if let existing = layout.apps.first(where: { $0.value.path == path || (app.bundleID != nil && $0.value.bundleID == app.bundleID) }) {
                if !exists(existing.value.url) { layout.apps[existing.key]?.path = path }
            } else if !layout.knownPaths.contains(path) {
                let id = UUID().uuidString
                layout.apps[id] = app
                let isGame = app.url.flatMap { Bundle(url: $0)?.infoDictionary?["LSApplicationCategoryType"] as? String }?.contains("games") == true
                let games = isGame ? layout.folders.first(where: { ["游戏","Games"].contains($0.value.name) })?.key : nil
                layout.append(id, to: games)
            }
        }
        layout.knownPaths = Set(scanned.compactMap(\.path))
    }
}

// 首次快照与工作副本分离，每次保存都校验 ID、文件夹结构、页容量并原子替换。
struct Store {
    let directory: URL
    static let standard = Store(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("MacLaunchpad", isDirectory: true))
    var current: URL { directory.appendingPathComponent("layout.json") }
    var original: URL { directory.appendingPathComponent("original.json") }

    static func read(_ url: URL) throws -> Layout {
        let layout = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: url))
        try layout.check()
        return layout
    }
    static func write(_ layout: Layout, to url: URL) throws {
        try layout.check()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(layout).write(to: url, options: .atomic)
    }
    func save(_ layout: Layout) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try Store.write(layout, to: current)
    }
    func load() throws -> Layout {
        let fm = FileManager.default
        if fm.fileExists(atPath: current.path) { return try Self.read(current) }
        let layout: Layout
        if fm.fileExists(atPath: original.path) {
            layout = try Self.read(original)
        } else {
            layout = (try? LaunchpadImporter.read()) ?? Catalog.fresh()
            guard !layout.apps.isEmpty else { throw LayoutError.noApps }
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try Self.write(layout, to: original)
        }
        try save(layout)
        return layout
    }
}
