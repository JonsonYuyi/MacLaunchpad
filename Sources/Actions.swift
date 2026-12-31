// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import UniformTypeIdentifiers

extension Board {
    @discardableResult
    func tell(_ text: String, _ detail: String, confirm: String? = nil) -> Bool {
        let alert = NSAlert()
        alert.messageText = text
        alert.informativeText = detail
        if let confirm {
            alert.addButton(withTitle: L10n.cancel.text)
            alert.addButton(withTitle: confirm)
        }
        isInPanel = true
        defer { isInPanel = false }
        return alert.runModal() == .alertSecondButtonReturn
    }

    // 先在值类型副本中变更，校验和写入都成功才替换屏幕上的布局。
    @discardableResult
    func change(remember: Bool = true, _ edit: (inout Layout) -> Void) -> Bool {
        var next = model
        edit(&next)
        guard next != model else { return false }
        do { try store.save(next) }
        catch { tell(L10n.cannotSave.text, error.localizedDescription); return false }
        if remember {
            history.append(model)
            if history.count > 40 { history.removeFirst() }
        }
        model = next
        if let menu = NSApp.mainMenu?.items.first(where: { $0.identifier == Self.layoutMenuID }) {
            menu.submenu = layoutMenu()
        }
        art.clear()
        selected = nil
        if results != nil { updateSearch() } else { refresh() }
        return true
    }
    @objc func undoChange() {
        if let old = history.last, change(remember: false, { $0 = old }) { history.removeLast() }
    }
    func scanInBackground() {
        // 读取应用包可能导致 I/O 等待，避免阻塞正在跟手的界面。
        let snapshot = model
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var candidate = snapshot
            Catalog.sync(&candidate, scanned: Catalog.scan())
            guard candidate != snapshot else { return }
            let updated = candidate
            DispatchQueue.main.async {
                guard let self, self.model == snapshot, self.window?.isVisible == true, (self.window as? LaunchWindow)?.isDismissing != true,
                      !self.editing, !self.isInPanel, self.dragID == nil, self.pressed == nil,
                      self.motion.offset == 0, CACurrentMediaTime() > self.slideEnds else { return }
                self.change(remember: false) { $0 = updated }
            }
        }
    }
    @objc func rescan() {
        let scanned = Catalog.scan()
        change(remember: false) { Catalog.sync(&$0, scanned: scanned) }
        art.clear()
        refresh()
    }
    @objc func restoreOriginal() { replaceLayout(store.original) }
    @objc func reimport() {
        do { try replace(LaunchpadImporter.read()) }
        catch { tell(L10n.cannotReadNative.text, error.localizedDescription) }
    }
    func replaceLayout(_ url: URL) {
        do { try replace(Store.read(url)) }
        catch { tell(L10n.cannotRead.text, error.localizedDescription) }
    }
    func replace(_ next: Layout) throws {
        guard tell(L10n.replaceTitle.text, L10n.replaceDetail.format(next.apps.count, next.folders.count), confirm: L10n.load.text) else { return }
        try Store.write(model, to: store.directory.appendingPathComponent("before-import.json"))
        reset()
        change { $0 = next }
    }
    @objc func exportJSON() {
        isInPanel = true
        defer { isInPanel = false }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = L10n.exportName.text
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Store.write(model, to: url) }
        catch { tell(L10n.cannotExport.text, error.localizedDescription) }
    }
    @objc func importJSON() {
        isInPanel = true
        defer { isInPanel = false }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        replaceLayout(url)
    }
    @objc func showData() {
        hide()
        NSWorkspace.shared.activateFileViewerSelecting([store.current])
    }
    func canTrash(_ id: String) -> Bool {
        guard let app = model.apps[id], let url = app.url, let bundleID = app.bundleID,
              !bundleID.hasPrefix("com.apple."), url.pathExtension == "app",
              [Catalog.roots[0], Catalog.roots[2]].contains(where: { $0.path == url.deletingLastPathComponent().path }),
              url.resolvingSymlinksInPath().path == url.path,
              Bundle(url: url)?.bundleIdentifier == bundleID,
              FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/_MASReceipt/receipt").path),
              NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else { return false }
        return true
    }
    func removeItem(_ id: String) {
        guard let app = model.apps[id] else { return }
        if !Catalog.exists(app.url) { change { $0.hide(id) }; return }
        guard canTrash(id), let url = app.url else { return }
        guard tell(L10n.trashTitle.format(app.name), L10n.trashDetail.text + "\n\n" + url.path, confirm: L10n.trash.text), canTrash(id) else { return }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            history.removeAll()
            change(remember: false) { layout in
                layout.hide(id)
                layout.hidden.removeAll { $0 == id }
                layout.apps[id] = nil
                layout.knownPaths.remove(url.path)
            }
        } catch { tell(L10n.cannotTrash.text, error.localizedDescription) }
    }

    static let layoutMenuID = NSUserInterfaceItemIdentifier("MacLaunchpad.Layout")

    func languageMenu() -> NSMenuItem {
        let parent = NSMenuItem(title: L10n.language.text, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: parent.title)
        for language in AppLanguage.allCases {
            let item = menu.addItem(withTitle: language.title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = language.rawValue
            item.state = AppLanguage.current == language ? .on : .off
        }
        parent.submenu = menu
        return parent
    }

    @objc private func selectLanguage(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let language = AppLanguage(rawValue: raw),
              language != AppLanguage.current else { return }
        AppLanguage.current = language
        updateLanguage()
    }

    func updateLanguage() {
        (NSApp.delegate as? Delegate)?.installMenu()
        title.setAccessibilityLabel(L10n.folderName.text)
        search.updateLanguage()
        art.clear()
        activePage.needsDisplay = true
        updateIndicators()
    }

    func layoutMenu() -> NSMenu {
        let menu = NSMenu(title: L10n.layout.text)
        func option(_ name: String, _ action: Selector, _ key: String = "") {
            let entry = menu.addItem(withTitle: name, action: action, keyEquivalent: key)
            entry.target = self
        }
        option(L10n.organize.text, #selector(toggleEditing))
        option(L10n.undoLayout.text, #selector(undoChange), "z")
        option(L10n.refreshApps.text, #selector(rescan), "r")
        if !model.hidden.isEmpty {
            let parent = menu.addItem(withTitle: L10n.restoreHidden.text, action: nil, keyEquivalent: "")
            let hidden = NSMenu()
            for id in model.hidden {
                let entry = hidden.addItem(withTitle: model.name(id), action: #selector(restoreItem(_:)), keyEquivalent: "")
                entry.representedObject = id
                entry.target = self
            }
            parent.submenu = hidden
        }
        menu.addItem(.separator())
        option(L10n.exportLayout.text, #selector(exportJSON))
        option(L10n.importLayout.text, #selector(importJSON))
        option(L10n.reimport.text, #selector(reimport))
        option(L10n.restoreInitial.text, #selector(restoreOriginal))
        option(L10n.revealLayout.text, #selector(showData))
        menu.addItem(.separator())
        if let delegate = NSApp.delegate as? Delegate { menu.addItem(delegate.gestureMenu()) }
        menu.addItem(languageMenu())
        if let delegate = NSApp.delegate as? Delegate {
            menu.addItem(.separator())
            delegate.updates.addItems(to: menu)
        }
        return menu
    }
    @objc func toggleEditing() { setEditing(!editing) }
    @objc func restoreItem(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { change { $0.restore(id) } }
    }
    @objc func contextAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        switch sender.tag {
        case 0: activate(id)
        case 1:
            if let url = model.apps[id]?.url {
                hide()
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        case 2: change { $0.hide(id) }
        case 3: removeItem(id)
        case 4: showFolder(id); title.selectText(nil)
        case 5: change { $0.unpack(id) }
        case 6: change { _ = $0.move(id, .insert(Location(folder: nil, page: self.rootIndex, index: self.model.pages[self.rootIndex].count))) }
        default: break
        }
    }
    override func rightMouseDown(with event: NSEvent) {
        let position = convert(event.locationInWindow, from: nil)
        guard let index = hit(position) else {
            NSMenu.popUpContextMenu(layoutMenu(), with: event, for: self)
            return
        }
        NSMenu.popUpContextMenu(iconMenu(for: ids[index]), with: event, for: self)
    }

    func iconMenu(for id: String) -> NSMenu {
        let menu = NSMenu()
        func entry(_ name: String, _ tag: Int) {
            let item = menu.addItem(withTitle: name, action: #selector(contextAction(_:)), keyEquivalent: "")
            item.representedObject = id
            item.tag = tag
            item.target = self
        }
        entry(L10n.open.text, 0)
        if let app = model.apps[id] {
            if Catalog.exists(app.url) { entry(L10n.reveal.text, 1) }
            if folder != nil { entry(L10n.moveOut.text, 6) }
            menu.addItem(.separator())
            entry(L10n.hideIcon.text, 2)
            if canTrash(id) { entry(L10n.trashMenu.text, 3) }
        } else {
            entry(L10n.rename.text, 4)
            entry(L10n.dissolve.text, 5)
        }
        return menu
    }
}
