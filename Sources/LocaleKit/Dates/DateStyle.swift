// LocaleKit/Dates/DateStyle.swift

/// What of a date and a time is written, and how.
///
/// Say how long it may be, or say which parts you want. Their order and what stands between them follow from the language.
///
///     locale.text(day, .long)                                      // December 27, 2026
///     locale.text(day, .dateTime.month(.wide).day())               // December 27
///     locale.text(moment, .medium.time(.short))                    // Dec 27, 2026, 6:05 PM
public struct DateStyle: Sendable, Hashable {
    public enum Length: Int, Sendable, Hashable { case full, long, medium, short }
    var date: Length?, time: Length?
    /// Letters for the parts, as Unicode's patterns have them.
    var parts = ""
    var isAtTime = true, hourDigits = 1

    /// Sunday, December 27, 2026
    public static let full = DateStyle(date: .full)
    /// December 27, 2026
    public static let long = DateStyle(date: .long)
    /// Dec 27, 2026
    public static let medium = DateStyle(date: .medium)
    /// 12/27/26
    public static let short = DateStyle(date: .short)
    /// Only the time.
    public static func time(_ l: Length) -> Self { DateStyle(time: l) }
    /// The date with the time.
    /// - Parameter isPhrase: Whether long dates say "December 27 at 6 PM". Otherwise it is "December 27, 6 PM", such as in a table.
    public func time(_ l: Length, isPhrase: Bool = true) -> Self { var s = self; s.time = l; s.isAtTime = isPhrase; return s }

    /// Nothing yet: add the parts that you want.
    public static let dateTime = DateStyle()
    /// - Parameter parts: Letters of Unicode's patterns in any order, such as "yMMMd" or "jm", where j is the hour as the region counts them.
    public static func parts(_ parts: String) -> Self { DateStyle(parts: parts) }

    /// How a name is written.
    public enum Name: Int, Sendable { case abbreviated = 3, wide, narrow }
    public enum Month: Int, Sendable { case numeric = 1, twoDigits, abbreviated, wide, narrow }
    private func with(_ s: Character, _ n: Int) -> Self { var x = self; x.parts += String(repeating: s, count: n); return x }
    public func era(_ n: Name = .abbreviated) -> Self { with("G", n == .abbreviated ? 1 : n.rawValue) }
    /// - Parameter digits: 2 for only the last two.
    public func year(digits: Int = 1) -> Self { with("y", digits) }
    public func quarter(_ n: Name = .abbreviated) -> Self { with("Q", n.rawValue) }
    public func month(_ m: Month = .abbreviated) -> Self { with("M", m.rawValue) }
    public func week() -> Self { with("w", 1) }
    public func day(digits: Int = 1) -> Self { with("d", digits) }
    public func weekday(_ n: Name = .abbreviated) -> Self { with("E", n.rawValue) }
    /// - Parameter digits: 2 for a zero before a single digit. Otherwise it is as usual in the language.
    public func hour(digits: Int = 1) -> Self { var s = with("j", 1); s.hourDigits = digits; return s }
    public func minute() -> Self { with("m", 1) }
    public func second() -> Self { with("s", 1) }
    /// - Parameter digits: How many digits of a second's parts.
    public func fraction(digits: Int = 3) -> Self { with("S", digits) }
    /// How far the clocks are from those in Greenwich.
    public func timeZone() -> Self { with("z", 1) }
}

/// Which parts a pattern has, and in what form.
///
/// Names have numbers below 0 and digits those from 256. So a name is nearer to another name than to digits.
struct Fields {
    /// Era, year, quarter, month, week, week of the month, weekday, day, day of the year, day's place in the month, period, hour, minute,
    /// second, fraction, zone.
    var kinds = InlineArray<16, Int>(repeating: 0), letters = InlineArray<16, UInt8>(repeating: 0), counts = InlineArray<16, UInt8>(repeating: 0)

    static func place(_ c: UInt8) -> Int? {
        switch c {
        case 71: 0; case 121, 89, 117, 85, 114: 1; case 81, 113: 2; case 77, 76: 3; case 119: 4; case 87: 5; case 69, 101, 99: 6; case 100: 7; case 68: 8; case 70: 9
        case 97, 98, 66: 10; case 72, 104, 75, 107: 11; case 109: 12; case 115: 13; case 83: 14; case 122, 90, 79, 118, 86, 88, 120: 15
        default: nil
        }
    }
    static func kind(_ c: UInt8, _ n: Int) -> Int {
        func name(_ d: Int = 0) -> Int { (n >= 6 ? -0x102 : n == 5 ? -0x101 : n == 4 ? -0x104 : -0x103) - d }
        switch c {
        case 71: return name()
        case 121: return 0x100 + n; case 89: return 0x110 + n; case 117: return 0x120 + n; case 114: return 0x130 + n; case 85: return name()
        case 81: return n <= 2 ? 0x100 + n : name(); case 113: return n <= 2 ? 0x110 + n : name(16)
        case 77: return n <= 2 ? 0x100 + n : name(); case 76: return n <= 2 ? 0x110 + n : name(16)
        case 69: return name(); case 99: return n <= 2 ? 0x120 + n : name(32); case 101: return n <= 2 ? 0x110 + n : name(16)
        case 97: return name(); case 98: return name(16); case 66: return name(48)
        case 104: return 0x1A0 + n; case 75: return 0x1B0 + n; case 72: return 0x100 + n; case 107: return 0x110 + n
        case 122: return n <= 3 ? -0x103 : -0x104; case 118: return n <= 3 ? -0x123 : -0x124; case 79: return n <= 3 ? -0x133 : -0x134
        case 90, 88, 120: return -0x143; case 86: return -0x153
        default: return 0x100 + n
        }
    }
    /// - Parameter isComplete: Whether hours up to 12 have a period, also if nobody says so.
    init(_ pattern: String, isComplete: Bool = true) {
        let u = pattern.utf8.span
        var i = 0, isQuoted = false
        while i < u.count {
            let c = u[i]
            if c == 39 { isQuoted.toggle(); i += 1; continue }
            guard !isQuoted, let p = Self.place(c) else { i += 1; continue }
            var n = 1
            while i + n < u.count, u[i + n] == c { n += 1 }
            kinds[p] = Self.kind(c, n); letters[p] = c; counts[p] = UInt8(min(n, 255)); i += n
        }
        if isComplete, letters[11] == 104 || letters[11] == 75, kinds[10] == 0 { kinds[10] = Self.kind(97, 1); letters[10] = 97; counts[10] = 1 }
    }
    init() {}
    static let date = 0..<10, time = 10..<16
    func only(_ r: Range<Int>) -> Self { var f = self; for i in 0..<16 where !r.contains(i) { f.kinds[i] = 0; f.letters[i] = 0; f.counts[i] = 0 }; return f }
    var isEmpty: Bool { for i in 0..<16 where kinds[i] != 0 { return false }; return true }
    /// How much another one differs, and what it lacks.
    func distance(_ o: Self) -> (Int, missing: Int) {
        var d = 0, m = 0
        for i in 0..<16 {
            let a = kinds[i], b = o.kinds[i]
            if a == b { continue }
            if a == 0 { d += 0x10000 } else if b == 0 { d += 0x1000; m |= 1 << i } else { d += (a - b).magnitude > 0 ? Int((a - b).magnitude) : 0 }
        }
        return (d, m)
    }
}

/// Finds patterns for a language and a calendar.
struct Patterns {
    let locale: Locale, calendar: Calendar, texts: Texts
    init(_ l: Locale) { locale = l; calendar = l.calendar; texts = l.texts }

    /// What languages have patterns for, and spans of time with the largest part that differs.
    private static let skeletons = LocaleData.skeletons.split(separator: " ").map { Fields(String($0)) }
    private static let intervals = LocaleData.intervals.split(separator: " ").map { k in
        let p = k.split(separator: ":")
        return (key: Fields(String(p[0])), largest: p[1].first ?? "y")
    }

    /// Where the texts of a calendar are. Those that it has in common with the others are in the general ones.
    private var own: Int? {
        switch calendar {
        case .gregorian: nil; case .buddhist: LocaleData.At.buddhist; case .japanese: LocaleData.At.japanese; case .roc: LocaleData.At.roc; case .persian: LocaleData.At.persian
        case .islamic, .islamicCivil: LocaleData.At.islamic; case .hebrew: LocaleData.At.hebrew; case .indian: LocaleData.At.indian; case .coptic: LocaleData.At.coptic
        case .ethiopic: LocaleData.At.ethiopic; case .chinese: LocaleData.At.chinese; case .dangi: LocaleData.At.dangi
        }
    }
    /// A text of the calendar, by its place among those that every calendar has.
    private func text(_ i: Int) -> String? {
        guard let own else { return nil }
        // Those that follow the moon have nothing in common with the others.
        return texts[own + i] ?? (calendar == .chinese || calendar == .dangi ? nil : texts[LocaleData.At.generic + i])
    }
    private func skeleton(_ i: Int) -> String? { own == nil ? texts[LocaleData.At.skeletons + i] : text(4 + i) }
    private func date(_ l: Int) -> String { (own == nil ? texts[LocaleData.At.dates + l] : text(l)) ?? "y-MM-dd" }

    func pattern(_ s: DateStyle) -> String {
        if !s.parts.isEmpty { return parts(s.parts, hourDigits: s.hourDigits) }
        let d = s.date.map { date($0.rawValue) }
        var t = s.time.map { texts[LocaleData.At.times + $0.rawValue] ?? "HH:mm" }
        if let p = t, let c = locale.hourCycle {
            // The other hours, with the same parts.
            let isTwelve = p.utf8.contains { $0 == 104 || $0 == 75 }
            if isTwelve != (c == .twelve) { t = parts("j" + (has(p, "ss") ? "ms" : "m") + (has(p, "zzzz") ? "zzzz" : has(p, "z") ? "z" : "")) }
        }
        guard let d else { return t ?? "" }
        guard let t, let l = s.date else { return d }
        return fill(joining(l, s.isAtTime), [t, d])
    }
    private func joining(_ l: DateStyle.Length, _ isAtTime: Bool) -> String {
        func at(_ i: Int) -> String? { own == nil ? texts[LocaleData.At.joined + i] : text(4 + Self.skeletons.count + i) }
        return (isAtTime ? at(4 + l.rawValue) : nil) ?? at(l.rawValue) ?? "{1} {0}"
    }

    /// The letters for the hour that the region has, and the one that its people use when they speak.
    private var hours: (usual: Character, spoken: Character, period: Character) {
        let h = Array(locale.region.hours), spoken = h.count > 1 ? h[1] : h[0], period: Character = h.count > 2 ? h[2] : "a"
        guard let c = locale.hourCycle, (c == .twelve) != (h[0] == "h" || h[0] == "K") else { return (h[0], spoken, period) }
        return c == .twelve ? ("h", "h", period) : ("H", "H", period)
    }
    /// Two patterns, for the beginning and the end of a time.
    /// - Parameter largest: The largest part that differs.
    func interval(_ want: Fields, _ largest: Character) -> (String, String)? {
        var least = 0x1000, found: String?, key = Fields()
        for (i, k) in Self.intervals.enumerated() {
            let c = k.largest
            guard c == largest || (largest == "h" || largest == "a") && c == "H" || largest == "a" && c == "h" && found == nil else { continue }
            let d = want.distance(k.key).0
            if d < least, let t = texts[LocaleData.At.intervals + 1 + i] { least = d; found = t; key = k.key }
        }
        guard let found else { return nil }
        let p = fit(found, key, want, 0)
        // The second half begins where a part comes for the second time.
        var seen = Set<Int>(), isQuoted = false, at = p.startIndex, previous: Character = " "
        while at < p.endIndex {
            let c = p[at]
            if c == "'" { isQuoted.toggle() }
            if !isQuoted, let a = c.asciiValue, c != previous, let f = Fields.place(a), !seen.insert(f).inserted { return (String(p[..<at]), String(p[at...])) }
            previous = c; at = p.index(after: at)
        }
        return nil
    }

    /// The pattern for parts in any order.
    func parts(_ all: String, hourDigits: Int = 1) -> String {
        let (s, isPlainHour) = plain(all)
        var p = joined(Fields(s))
        if isPlainHour, hours.usual != "H" { p = swap(p, "H", String(hours.usual)) }
        if hourDigits == 2, let c = p.first(where: { "hHkK".contains($0) }), !has(p, String([c, c])) { p = swap(p, String(c), String([c, c])) }
        return p
    }
    /// Parts without j, J and C, and the hour that they stand for.
    func usual(_ all: String) -> String { plain(all).0 }
    private func plain(_ all: String) -> (String, isPlainHour: Bool) {
        var s = "", isPlainHour = false
        let h = hours, u = Array(all)
        var i = 0
        while i < u.count {
            let c = u[i]
            var n = 1
            while i + n < u.count, u[i + n] == c { n += 1 }
            i += n
            if c == "J" { isPlainHour = true; s += "H"; continue }
            guard c == "j" || c == "C" else { s += String(repeating: c, count: n); continue }
            // More letters are longer names for the parts of the day.
            let hour = c == "j" ? h.usual : h.spoken
            if hour == "h" || hour == "K" { s += String(repeating: c == "j" ? "a" : h.period, count: n < 3 ? 1 : 3 + (n - 1) / 2) }
            s.append(hour)
        }
        return (s, isPlainHour)
    }
    private func joined(_ want: Fields) -> String {
        let date = want.only(Fields.date), time = want.only(Fields.time)
        // A zone alone is only an addition.
        if date.isEmpty || time.isEmpty || time.only(10..<15).isEmpty { return best(want) }
        let isName = want.kinds[3] < 0, l: DateStyle.Length = isName && want.counts[3] == 4 ? (want.kinds[6] != 0 ? .full : .long) : isName && want.counts[3] == 3 ? .medium : .short
        return fill(joining(l, false), [best(time), best(date)])
    }

    /// The pattern that is nearest, with what it lacks behind it.
    private func best(_ all: Fields) -> String {
        var want = all, fraction = 0
        // Parts of a second go with the seconds.
        if want.kinds[14] != 0, want.kinds[13] != 0 { fraction = Int(want.counts[14]); want.kinds[14] = 0 }
        var (p, key, missing) = nearest(want)
        p = fit(p, key, all, fraction)
        while missing != 0 {
            var rest = want
            for i in 0..<16 where missing >> i & 1 == 0 { rest.kinds[i] = 0 }
            let (q, k, left) = nearest(rest), added = missing & ~left
            if added == 0 { break }
            // Its highest part says how it is added.
            let top = Int.bitWidth - 1 - added.leadingZeroBitCount, hasTime = !all.only(10..<15).isEmpty
            let place = [0, 1, 2, 3, 4, 4, hasTime ? 12 : 6, 5, 5, 5, 7, 7, 8, 9, 9, hasTime ? 10 : 11][top]
            p = fill(texts[LocaleData.At.append + place] ?? "{0} {1}", [p, fit(q, k, all, fraction), texts[LocaleData.At.partNames + place].map { "'" + $0 + "'" } ?? ""])
            missing = left
        }
        return p
    }
    private func nearest(_ want: Fields) -> (String, key: Fields?, missing: Int) {
        var least = Int.max, found = "", missing = 0, key: Fields?
        func look(_ f: Fields, _ p: String, _ isKey: Bool = true) {
            let (d, m) = want.distance(f)
            if d < least { least = d; found = p; missing = m; key = isKey ? f : nil }
        }
        // The text is only needed for those that could be it.
        for i in Self.skeletons.indices where want.distance(Self.skeletons[i]).0 < least { if let p = skeleton(i) { look(Self.skeletons[i], p) } }
        // Single parts are always there.
        for (i, c) in ["G", "y", "Q", "L", "w", "W", "ccc", "d", "D", "F", "a", "H", "m", "s", "S", "v"].enumerated() where want.kinds[i] != 0 && (i < 15 || want.only(0..<15).isEmpty) {
            let isName = want.kinds[i] < 0
            look(Fields(c, isComplete: false), isName && i == 3 ? "LLL" : isName && i == 2 ? "QQQ" : c)
        }
        return (found, key, missing)
    }
    /// Names and digits as long as they were asked for. What was asked for as it is in the language's own list stays as it is there.
    private func fit(_ pattern: String, _ key: Fields?, _ want: Fields, _ fraction: Int) -> String {
        var out = "", isQuoted = false
        let u = pattern.unicodeScalars
        var i = u.startIndex
        while i < u.endIndex {
            let c = u[i]
            var j = u.index(after: i), n = 1
            if c == "'" { isQuoted.toggle(); out.unicodeScalars.append(c); i = j; continue }
            guard !isQuoted, c.value < 128, let p = Fields.place(UInt8(c.value)) else { out.unicodeScalars.append(c); i = j; continue }
            while j < u.endIndex, u[j] == c { n += 1; j = u.index(after: j) }
            i = j
            var letter = c
            if want.kinds[p] != 0, c != "U" {
                let l = want.letters[p], isName = Fields.kind(UInt8(c.value), n) < 0
                var m = l == 69 ? max(Int(want.counts[p]), 3) : Int(want.counts[p])
                if let key, l != 99, l != 101, (key.letters[p] == 69 ? max(Int(key.counts[p]), 3) : Int(key.counts[p])) == m || isName != (want.kinds[p] < 0) { m = n }
                n = m
                if p != 11, p != 3, p != 6, p != 1 || l == 89, p != 10 || l != 97 { letter = Unicode.Scalar(l) }
            }
            for _ in 0..<n { out.unicodeScalars.append(letter) }
            if p == 13, fraction > 0 { out += String(decoding: (locale.usesLatinDigits ? locale.facts.latinNumber : locale.facts.number).signs.decimal, as: UTF8.self) + String(repeating: "S", count: fraction) }
        }
        return out
    }
}
