import Foundation
import Testing
import LocaleKit

func lines(_ file: String) throws -> [Substring] {
    let url = try #require(Bundle.module.url(forResource: file, withExtension: nil, subdirectory: "Files"))
    return try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
}

@Suite struct CollationTests {
    @Test("Unicode's own test, every 40th line", arguments: ["non_ignorable", "shifted"]) func conformance(_ name: String) throws {
        let c = Collator(ignoresPunctuation: name == "shifted")
        var last = "", lastKey = c.key(for: "")
        for l in try lines(name + ".txt") {
            let s = String(String.UnicodeScalarView(l.split(separator: " ").compactMap { Unicode.Scalar(UInt32($0, radix: 16)!) }))
            let k = c.key(for: s)
            #expect(c.compare(last, s) <= 0 && c.compare(s, last) >= 0, "\(l)")
            #expect(!(k < lastKey), "\(l)")
            last = s; lastKey = k
        }
    }
    @Test(arguments: [
        ("de", ["Ofen", "öffnen", "Offenbach", "Öl", "Zug"], ["Ofen", "Offenbach", "öffnen", "Öl", "Zug"]),
        ("sv", ["Zebra", "ö", "å", "ä", "a"], ["a", "Zebra", "å", "ä", "ö"]),
        ("es", ["nz", "ñu", "o"], ["nz", "ñu", "o"]),
        ("cs", ["ch", "h", "i", "c", "č"], ["c", "č", "h", "ch", "i"]),
        ("lt", ["y", "i", "k", "j"], ["i", "y", "j", "k"]),
        ("da", ["ø", "å", "æ", "z", "aa"], ["z", "æ", "ø", "å", "aa"]),
        ("ru", ["Я", "а", "ё", "е", "б", "A"], ["а", "б", "е", "ё", "Я", "A"]),
        ("zh", ["张", "李", "王", "陈"], ["陈", "李", "王", "张"]),
        ("ja", ["が", "か", "イ", "あ"], ["あ", "イ", "か", "が"]),
        ("en", ["file 10", "file 9", "File 1"], ["File 1", "file 9", "file 10"]),
    ]) func languages(_ l: String, _ all: [String], _ sorted: [String]) { #expect(all.sorted(in: Locale(l)) == sorted) }

    @Test func kinds() {
        #expect(["Göbel", "Goethe", "Goldmann", "Götz"].sorted(in: Locale("de")) == ["Göbel", "Goethe", "Goldmann", "Götz"])
        #expect(Collator(Locale("de"), kind: .phonebook).sorted(["Goldmann", "Götz", "Goethe", "Göbel"]) == ["Göbel", "Goethe", "Götz", "Goldmann"])
        #expect(Collator(strength: .primary).isSame("Résumé", "resume"))
        #expect(!Collator(strength: .secondary).isSame("Résumé", "resume"))
        #expect(Collator(strength: .secondary).isSame("Resume", "resume"))
        #expect(Collator(Locale("da")).isLess("A", "a") && Collator(Locale("en")).isLess("a", "A"))
        #expect(Collator(ignoresPunctuation: true).isSame("co-op", "coop"))
        #expect(Collator(first: ["Cyrl"]).isLess("я", "a"))
    }
    /// Keys and sorting say the same as comparing.
    @Test(arguments: ["en", "fr-CA", "ar", "th", "ko", "zh-Hant", "my", "hu"]) func agreement(_ l: String) {
        let letters = Array("aAáäbcCçdDzsyChcsdz1290-_ .กขเแะابتثجحخかがカア가각힣中文字𠀀မြန်မာő́̈".unicodeScalars)
        var seed: UInt64 = 7
        func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) % n }
        for isNumeric in [false, true] {
            let c = Collator(Locale(l), isNumeric: isNumeric)
            let all = (0..<300).map { _ in String(String.UnicodeScalarView((0..<next(8)).map { _ in letters[next(letters.count)] })) }, keys = all.map { c.key(for: $0) }
            for i in 1..<all.count {
                let d = c.compare(all[i - 1], all[i])
                #expect(d.signum() == -c.compare(all[i], all[i - 1]).signum())
                #expect(d.signum() == (keys[i - 1] < keys[i] ? -1 : keys[i] < keys[i - 1] ? 1 : 0), "\(all[i - 1]) \(all[i])")
            }
            let s = c.sorted(all)
            for (a, b) in zip(s, s.dropFirst()) { #expect(c.compare(a, b) <= 0) }
        }
    }
    @Test func sections() {
        let en = Sections(Locale("en"))
        #expect(en.titles.count == 27 && en.titles.last == "#")
        #expect(["Émile", "zoo", "Ærø", "1st", "Анна", "", "apple"].map { en.titles[en[of: $0]] } == ["E", "Z", "A", "#", "#", "#", "A"])
        let cs = Sections(Locale("cs"))
        #expect(["Chrudim", "Cheb", "Hradec", "Čáslav"].map { cs.titles[cs[of: $0]].uppercased() } == ["CH", "CH", "H", "Č"])
        let zh = Sections(Locale("zh"))
        #expect(["张三", "阿姨", "Anna", "北京", "王"].map { zh.titles[zh[of: $0]] } == ["Z", "A", "A", "B", "W"])
        let tw = Sections(Locale("zh-Hant"))
        #expect(["一", "丁", "王", "Anna"].map { tw.titles[tw[of: $0]] } == ["1劃", "2劃", "4劃", "#"])
        let ja = Sections(Locale("ja"))
        #expect(["がっこう", "アメリカ", "ん"].map { ja.titles[ja[of: $0]] } == ["か", "あ", "わ"])
        let ru = Sections(Locale("ru"))
        #expect(["Ёлка", "Anna"].map { ru.titles[ru[of: $0]] } == ["Е", "#"])
    }
    @Test func searching() {
        func found(_ l: String, _ w: String, _ t: String, _ s: Collator.Strength = .primary) -> String? { Collator(Locale(l), kind: .search, strength: s).range(of: w, in: t).map { String(t[$0]) } }
        #expect(found("en", "resume", "My Résumé.pdf") == "Résumé")
        #expect(found("de", "strasse", "Hauptstraße 5") == "straße")
        #expect(found("en", "xyz", "My Résumé.pdf") == nil)
        #expect(found("en", "É", "ee e\u{301}e", .secondary) == "e\u{301}")
        #expect(found("sv", "a", "å") == nil)
        #expect(found("en", "a", "å") == "å")
        #expect(found("ko", "한국", "대한국인") == "한국")
        #expect(found("en", "", "abc") == "")
    }
}
