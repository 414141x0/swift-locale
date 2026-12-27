// LocaleKit/Locale.swift

/// A language, and where it is spoken. It writes numbers, amounts, dates and lists.
///
///     let locale = Locale("de-CH")
///     locale.text(1234.5, .currency("CHF"))        // CHF 1’234.50
///     locale.text(Day(2026, 12, 27), .long)        // 27. Dezember 2026
///     locale.text(["A", "B", "C"])                 // A, B und C
public struct Locale: Sendable {
    /// Such as "en", "pt-BR" or "zh-Hant-HK".
    public var language: String { didSet { shelf = Shelf(language) } }
    private var shelf: Shelf
    /// Whether numbers have the digits of the West where the language has others.
    public var usesLatinDigits = false
    /// Which hours a day has. If it isn't said, those that are usual in the region.
    public var hourCycle: HourCycle?
    /// The calendar. If it isn't said, the usual one of the region.
    public var calendar: Calendar { get { ownCalendar ?? region.calendar } set { ownCalendar = newValue } }
    private var ownCalendar: Calendar?

    /// How hours are counted.
    public enum HourCycle: UInt8, Sendable, Hashable {
        /// 12 hours with morning and afternoon, or 24.
        case twelve, twentyFour
    }

    public init(_ language: String = "en") { self.language = language; shelf = Shelf(language) }

    var facts: Facts { shelf.facts }
    var texts: Texts { shelf.facts.texts }

    /// Without region and script.
    public var base: String { facts.base }
    /// Itself and what it falls back to, from the most exact to the language alone.
    var chain: [String] { facts.chain }
    /// Whether lines run from right to left.
    public var isRightToLeft: Bool { facts.isRightToLeft }
    /// What the language calls itself, such as "Deutsch".
    public var name: String { name(of: self) ?? language }
    /// What another language is called in this one.
    public func name(of other: Locale) -> String? {
        for n in other.chain { if let i = place(n, in: LocaleData.languages), let t = texts[LocaleData.At.languages + i] { return t } }
        return nil
    }
    /// Texts between the quotation marks of the language.
    public func quoted(_ s: String) -> String { (texts[LocaleData.At.quotes] ?? "“") + s + (texts[LocaleData.At.quotes + 1] ?? "”") }

    // MARK: Regions

    var region: Facts.Region { facts.region }
    /// The day that weeks begin with: 0 is Sunday.
    public var firstWeekday: Int { region.firstWeekday }
    /// How many days of the first week have to be in its year.
    public var minimalDaysInFirstWeek: Int { region.minimalDays }
    /// Whether nobody works on a day of the week, where 0 is Sunday.
    public func isWeekend(_ weekday: Int) -> Bool { let w = region.weekend; return w.0 <= w.1 ? (w.0...w.1).contains(weekday) : weekday >= w.0 || weekday <= w.1 }
    /// The money of the region, such as "EUR", or an empty text.
    public var currency: String { region.currency }

    // MARK: Plural forms

    /// The forms that words can have for a number of things.
    public enum Plural: UInt8, Sendable, CaseIterable { case zero, one, two, few, many, other }
    /// Which form a language has for a number of things: "1 file", "2 files".
    public func plural(_ count: Int) -> Plural { let n = Int(count.magnitude); return LocaleData.cardinal(facts.cardinal, n: Double(n), i: n, v: 0, f: 0, t: 0) }
    /// Which form it has for a place in a row: "1st", "2nd".
    public func ordinal(_ place: Int) -> Plural { let n = Int(place.magnitude); return LocaleData.ordinal(facts.ordinal, n: Double(n), i: n, v: 0, f: 0, t: 0) }

    // MARK: Lists

    /// What a list means.
    public enum ListKind: Int, Sendable { case and, or, unit }
    /// How long texts are.
    public enum Width: Int, Sendable, Hashable { case wide, short, narrow }
    /// "A, B and C".
    public func text(_ all: [String], _ kind: ListKind = .and, width: Width = .wide) -> String {
        guard var out = all.last else { return "" }
        if all.count == 1 { return out }
        let at = LocaleData.At.lists + (kind.rawValue * 3 + width.rawValue) * 4
        func join(_ i: Int, _ a: String, _ b: String) -> String { fill(texts[at + i] ?? texts[LocaleData.At.lists + kind.rawValue * 12 + i] ?? "{0}, {1}", [a, b]) }
        // Some words change with the sound behind them.
        func link(_ i: Int, _ a: String, _ b: String) -> String {
            var s = join(i, a, b)
            if base == "es", kind != .unit {
                let l = b.lowercased(), isI = (l.hasPrefix("i") || l.hasPrefix("hi")) && !l.hasPrefix("hia") && !l.hasPrefix("hie") && !l.hasPrefix("ia") && !l.hasPrefix("ie")
                if kind == .and, isI { s = fill(swap(texts[at + i] ?? "", " y ", " e "), [a, b]) }
                if kind == .or, l.hasPrefix("o") || l.hasPrefix("ho") || l.hasPrefix("8") { s = fill(swap(texts[at + i] ?? "", " o ", " u "), [a, b]) }
            } else if base == "he", kind == .and, let c = b.unicodeScalars.first, !(0x5D0...0x5EA).contains(c.value) { s = fill(swap(texts[at + i] ?? "", "ו{1}", "ו-{1}"), [a, b]) }
            return s
        }
        if all.count == 2 { return link(0, all[0], out) }
        out = link(3, all[all.count - 2], out)
        for i in stride(from: all.count - 3, through: 0, by: -1) { out = join(i == 0 ? 1 : 2, all[i], out) }
        return out
    }
}
extension Locale: Hashable {
    public static func == (a: Self, b: Self) -> Bool { a.language == b.language && a.usesLatinDigits == b.usesLatinDigits && a.hourCycle == b.hourCycle && a.ownCalendar == b.ownCalendar }
    public func hash(into h: inout Hasher) { h.combine(language); h.combine(usesLatinDigits); h.combine(hourCycle); h.combine(ownCalendar) }
}

/// Puts values where a pattern has `{0}` and `{1}`.
func fill(_ pattern: String, _ values: [String]) -> String {
    var out = "", name: Int?
    for c in pattern.unicodeScalars {
        if c == "{" { name = 0 } else if c == "}", let n = name { if n < values.count { out += values[n] }; name = nil } else if let n = name { name = n * 10 + Int(c.value) - 48 } else { out.unicodeScalars.append(c) }
    }
    return out
}
/// Another text in place of each that is found.
func swap(_ s: String, _ a: String, _ b: String) -> String {
    var out = "", rest = Substring(s)
    while !rest.isEmpty { if rest.hasPrefix(a) { out += b; rest = rest.dropFirst(a.count) } else { out.append(rest.removeFirst()) } }
    return out
}
/// Whether a text contains another one, letter by letter.
func has(_ s: some StringProtocol, _ part: String) -> Bool {
    let a = Array(s.utf8), b = Array(part.utf8)
    return a.count >= b.count && (0...(a.count - b.count)).contains { i in (0..<b.count).allSatisfy { a[i + $0] == b[$0] } }
}
