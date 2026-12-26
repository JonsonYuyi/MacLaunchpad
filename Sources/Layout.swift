// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// 每一页都独立存储。不能先把所有图标摊平再每 35 个分页，否则手动留出的空位会消失。
struct Application: Codable, Equatable {
    var name: String
    var path: String?
    var bundleID: String?
    var url: URL? { path.map { URL(fileURLWithPath: $0) } }
}

struct Folder: Codable, Equatable {
    var name: String
    var pages: [[String]]
    var members: [String] { pages.flatMap { $0 } }
}

struct Location: Equatable {
    var folder: String?
    var page: Int
    var index: Int
}

enum Drop: Equatable {
    case insert(Location)
    case merge(String)
}

enum LayoutError: LocalizedError {
    case invalid, noDatabase, noApps
    var errorDescription: String? {
        switch self {
        case .invalid: return L10n.invalidLayout.text
        case .noDatabase: return L10n.noDatabase.text
        case .noApps: return L10n.noApps.text
        }
    }
}

struct Layout: Codable, Equatable {
    static let columns = 7, rows = 5
    static let capacity = columns * rows
    var version = 1
    var pages: [[String]] = [[]]
    var apps: [String: Application] = [:]
    var folders: [String: Folder] = [:]
    var hidden: [String] = []
    // 原启动台有意不显示的辅助程序保持原状，后续新增的 App 才追加。
    var knownPaths: Set<String> = []
    var visibleApps: [String] {
        pages.flatMap { $0 }.flatMap { folders[$0]?.members ?? [$0] }
    }

    func name(_ id: String) -> String { apps[id]?.name ?? folders[id]?.name ?? "" }
    func pages(in folder: String?) -> [[String]] {
        if let folder { return folders[folder]?.pages ?? [] }
        return pages
    }

    func check() throws {
        let root = pages.flatMap { $0 }
        let all = visibleApps + hidden
        guard version == 1, !pages.isEmpty, Set(root).count == root.count,
              Set(folders.keys).isDisjoint(with: apps.keys),
              Set(folders.keys).isSubset(of: root),
              Set(all).count == all.count, Set(all) == Set(apps.keys),
              (pages + folders.values.flatMap { $0.pages }).allSatisfy({ $0.count <= Self.capacity }),
              folders.values.allSatisfy({ !$0.members.isEmpty && !$0.name.isEmpty }),
              apps.values.allSatisfy({ app in
                  guard let path = app.path else { return true }
                  return path.hasPrefix("/") && path.lowercased().hasSuffix(".app")
              }) else { throw LayoutError.invalid }
    }

    func location(of id: String) -> Location? {
        for (p, list) in pages.enumerated() {
            if let i = list.firstIndex(of: id) { return Location(folder: nil, page: p, index: i) }
        }
        for (f, folder) in folders {
            for (p, list) in folder.pages.enumerated() {
                if let i = list.firstIndex(of: id) { return Location(folder: f, page: p, index: i) }
            }
        }
        return nil
    }

    private mutating func editPages(of folder: String?, _ action: (inout [[String]]) -> Void) {
        if let folder { action(&folders[folder]!.pages) } else { action(&pages) }
    }

    private mutating func insert(_ id: String, at target: Location) {
        editPages(of: target.folder) { lists in
            if target.page == lists.count { lists.append([]) }
            var p = target.page
            lists[p].insert(id, at: min(lists[p].count, target.index))
            while lists[p].count > Self.capacity {
                let overflow = lists[p].removeLast()
                p += 1
                if p == lists.count { lists.append([]) }
                lists[p].insert(overflow, at: 0)
            }
        }
    }

    mutating func append(_ id: String, to folder: String? = nil) {
        let lists = pages(in: folder)
        insert(id, at: Location(folder: folder, page: max(0, lists.count - 1), index: lists.last?.count ?? 0))
    }

    private mutating func tidy(_ folder: String?) {
        if let f = folder {
            folders[f]?.pages.removeAll { $0.isEmpty }
            if let members = folders[f]?.members, members.count <= 1, let pos = location(of: f) {
                pages[pos.page].replaceSubrange(pos.index...pos.index, with: members)
                folders[f] = nil
            }
        }
        pages.removeAll { $0.isEmpty }
        if pages.isEmpty { pages = [[]] }
    }

    // 先定位，后移动，最后清理空页。拖放过程中不落盘，取消拖动不改变布局。
    @discardableResult
    mutating func move(_ id: String, _ drop: Drop) -> Bool {
        guard let from = location(of: id) else { return false }
        switch drop {
        case .insert(var to):
            guard to.page >= 0, to.index >= 0, to.page <= pages(in: to.folder).count,
                  to.folder == nil || (folders[to.folder!] != nil && apps[id] != nil) else { return false }
            if to.folder == from.folder && to.page == from.page && to.index > from.index { to.index -= 1 }
            if to == from { return false }
            editPages(of: from.folder) { $0[from.page].remove(at: from.index) }
            insert(id, at: to)
        case .merge(let target):
            guard target != id, apps[id] != nil, let dest = location(of: target),
                  dest.folder == nil, from.folder != target else { return false }
            if folders[target] != nil {
                append(id, to: target)
            } else {
                let key = UUID().uuidString
                folders[key] = Folder(name: L10n.newFolder.text, pages: [[target, id]])
                pages[dest.page][dest.index] = key
            }
            editPages(of: from.folder) { $0[from.page].remove(at: from.index) }
        }
        tidy(from.folder)
        return true
    }

    mutating func hide(_ id: String) {
        guard apps[id] != nil, let from = location(of: id) else { return }
        editPages(of: from.folder) { $0[from.page].remove(at: from.index) }
        hidden.append(id)
        tidy(from.folder)
    }

    mutating func restore(_ id: String) {
        guard let index = hidden.firstIndex(of: id) else { return }
        hidden.remove(at: index)
        append(id)
    }

    mutating func unpack(_ id: String) {
        guard let folder = folders[id], let pos = location(of: id) else { return }
        folders[id] = nil
        pages[pos.page].remove(at: pos.index)
        for child in folder.members.reversed() { insert(child, at: pos) }
    }

    func matches(_ query: String) -> [String] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var prefix = [String](), remainder = [String]()
        for id in visibleApps {
            guard let app = apps[id] else { continue }
            let names = [app.name.lowercased(), app.url?.deletingPathExtension().lastPathComponent.lowercased() ?? ""]
            if names.contains(where: { $0.hasPrefix(q) }) { prefix.append(id) }
            else if names.contains(where: { $0.localizedStandardContains(q) }) { remainder.append(id) }
        }
        return prefix + remainder
    }
}

extension Array {
    func paged(size: Int = Layout.capacity) -> [[Element]] {
        if isEmpty { return [[]] }
        return stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
