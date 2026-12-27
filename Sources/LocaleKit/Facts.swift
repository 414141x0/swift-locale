// LocaleKit/Facts.swift

/// What follows from the name of a language and a region.
final class Facts: Sendable {
    struct Region { var firstWeekday = 1, minimalDays = 1, weekend = (6, 0), hours = "H", currency = "", calendar = Calendar.gregorian }
    let base: String, script: String, chain: [String], isRightToLeft: Bool, texts: Texts, region: Region
    /// Which rules the language has for plural forms.
    let cardinal: Int, ordinal: Int
    /// The usual numbers, with the digits of the language and with those of the West.
    let number: NumberFormatter.Parts, latinNumber: NumberFormatter.Parts

    init(_ language: String) {
        // Its parts, however they were written.
        var base = "", script = "", region = ""
        for (i, p) in language.split(whereSeparator: { $0 == "-" || $0 == "_" }).enumerated() {
            let u = p.utf8
            if i == 0 { base = p.lowercased(); continue }
            if u.count == 1 { break }
            if u.count == 4, script.isEmpty { script = p.prefix(1).uppercased() + p.dropFirst().lowercased() }
            if u.count == 2 || u.count == 3 && u.allSatisfy({ $0 < 58 }), region.isEmpty { region = p.uppercased() }
        }
        switch base { case "iw": base = "he"; case "in": base = "id"; case "nb": base = "no"; case "ji": base = "yi"; case "tl": base = "fil"; default: break }
        if script.isEmpty, base == "zh" || base == "yue", ["TW", "HK", "MO"].contains(region) || base == "yue" && region != "CN" { script = "Hant" }

        var chain: [String] = []
        for s in script.isEmpty ? [""] : ["-" + script, ""] { for r in region.isEmpty ? [""] : ["-" + region, ""] { chain.append(base + s + r) } }
        if base == "nn" { chain.append("no") }
        if base == "yue" { chain.append(script == "Hant" ? "zh-Hant" : "zh") }
        self.base = base; self.script = script; self.chain = chain
        texts = Texts(chain.first { LocaleData.texts($0) != nil } ?? "und")
        isRightToLeft = script.isEmpty ? ["ar", "he", "fa", "ur", "ps", "sd", "ug", "yi", "dv", "ckb", "syr", "ks", "azb", "lrc", "mzn", "bal", "nqo"].contains(base)
            : ["Arab", "Hebr", "Thaa", "Syrc", "Nkoo", "Adlm", "Rohg"].contains(script)

        if region.isEmpty { region = String((find(script.isEmpty ? base : base + "-" + script, in: LocaleData.likely) ?? find(base, in: LocaleData.likely) ?? "Latn-001").split(separator: "-").last ?? "001") }
        // Such as "1060HEURg": the first day, the days of the first week, the weekend, hours, money and calendar.
        let d = Array((find(region, in: LocaleData.regions) ?? find("001", in: LocaleData.regions) ?? "1160H---g").utf8)
        var r = Region(firstWeekday: Int(d[0]) - 48, minimalDays: Int(d[1]) - 48, weekend: (Int(d[2]) - 48, Int(d[3]) - 48))
        r.currency = d[d.count - 4] == 45 ? "" : String(decoding: d[(d.count - 4)..<(d.count - 1)], as: UTF8.self)
        r.hours = find(base + "-" + region, in: LocaleData.hours) ?? String(decoding: d[4..<(d.count - 4)], as: UTF8.self)
        r.calendar = switch d[d.count - 1] { case 112: .persian; case 98: .buddhist; default: .gregorian }
        self.region = r

        let rules = base == "pt" && region == "PT" ? "pt-PT" : base
        cardinal = LocaleData.cardinalRule(rules); ordinal = LocaleData.ordinalRule(rules)
        number = NumberFormatter.Parts(texts, cardinal, .decimal, usesLatinDigits: false)
        latinNumber = number.signs.isLatin ? number : NumberFormatter.Parts(texts, cardinal, .decimal, usesLatinDigits: true)
    }
}
