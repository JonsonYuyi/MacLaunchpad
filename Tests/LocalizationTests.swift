// SPDX-License-Identifier: GPL-3.0-only
import Foundation

func checkLocalizations() throws {
    let expected = Set(L10n.allCases.map(\.rawValue))
    for language in [AppLanguage.english, .simplifiedChinese] {
        let path = "Resources/\(language.rawValue).lproj/Localizable.strings"
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let table = try PropertyListSerialization.propertyList(from: data, format: nil) as! [String:String]
        precondition(Set(table.keys) == expected)
        for key in expected {
            precondition(table[key] != "" && language.lookup(key) == table[key], "Missing translation for \(key) in \(path)")
        }
        let counts = String(format: language.lookup("replaceDetail"), 127, 3)
        precondition(counts.contains("127") && counts.contains("3") && counts.contains("before-import.json"))
        let quoted = String(format: language.lookup("trashTitle"), "100% Example")
        precondition(quoted.contains("100% Example"))
    }
    precondition(AppLanguage.english.lookup("search") == "Search")
    precondition(AppLanguage.simplifiedChinese.lookup("search") == "搜索")
    precondition(L10n.search.text == AppLanguage.current.resolved.lookup("search"))
    var sample = Layout()
    for id in ["1", "2"] {
        sample.apps[id] = Application(name: id, path: nil, bundleID: nil)
        sample.append(id)
    }
    precondition(sample.move("1", .merge("2")))
    precondition(sample.folders.values.first?.name == L10n.newFolder.text)
    print("PASS \(expected.count) English and Simplified Chinese strings, formatting and default folder name")
}
