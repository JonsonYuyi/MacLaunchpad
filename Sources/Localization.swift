// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// Keep language selection independent of the layout and macOS language settings.
enum AppLanguage: String, CaseIterable {
    case system, english = "en", simplifiedChinese = "zh-Hans"
    static let key = "interfaceLanguage"

    static var current: Self {
        get { Self(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
        set {
            if newValue == .system { UserDefaults.standard.removeObject(forKey: key) }
            else { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
        }
    }

    var title: String {
        switch self {
        case .system: return L10n.systemDefault.text
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }

    var resolved: Self {
        guard self == .system else { return self }
        return Bundle.main.preferredLocalizations.first == "zh-Hans" ? .simplifiedChinese : .english
    }

    private static let tables: [Self: Bundle] = {
        var result = [Self: Bundle]()
        for language in allCases where language != .system {
            if let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj") {
                result[language] = Bundle(path: path)
            }
        }
        return result
    }()

    func lookup(_ key: String) -> String {
        let value = Self.tables[resolved]?.localizedString(forKey: key, value: nil, table: nil)
        if let value, value != key { return value }
        return Self.tables[.english]?.localizedString(forKey: key, value: nil, table: nil) ?? key
    }
}

enum L10n: String, CaseIterable {
    case language
    case systemDefault
    case dismiss
    case quit
    case edit
    case cut
    case copy
    case paste
    case selectAll
    case layout
    case organize
    case undoLayout
    case refreshApps
    case restoreHidden
    case exportLayout
    case importLayout
    case reimport
    case restoreInitial
    case revealLayout
    case open
    case reveal
    case moveOut
    case hideIcon
    case trashMenu
    case rename
    case dissolve
    case folder
    case newFolder
    case folderName
    case unknownApp
    case missingApp
    case emptyPage
    case noResults
    case search
    case clearSearch
    case previewTerm
    case missingTitle
    case missingDetail
    case checkForUpdates
    case updatePolicy
    case updateNever
    case updateNotify
    case updateAutomatic
    case updateOnQuit
    case gestures
    case off
    case pinchOnly
    case pinchAndSpread
    case enableGestures
    case enable
    case keepDesktop
    case handleSpread
    case externalTrackpad
    case externalStart
    case externalListening
    case externalWaiting
    case externalUnavailable
    case gesturePrivacy
    case unavailable
    case noTrackpad
    case cancel
    case load
    case cannotSave
    case cannotReadNative
    case cannotRead
    case replaceTitle
    case replaceDetail
    case exportName
    case cannotExport
    case trashTitle
    case trashDetail
    case trash
    case cannotTrash
    case cannotOpen
    case invalidLayout
    case noDatabase
    case noApps

    var text: String { AppLanguage.current.lookup(rawValue) }
    func format(_ arguments: CVarArg...) -> String {
        String(format: text, arguments: arguments)
    }
}
