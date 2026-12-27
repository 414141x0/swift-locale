// LocaleKit/Numbers.swift

/// How a number is written.
public struct NumberStyle: Sendable, Hashable {
    enum Kind: Sendable, Hashable { case decimal, percent, currency(String), unit(MeasurementUnit, Locale.Width) }
    var kind: Kind
    /// How many digits there are after the point: at least the first, at most the last number. If it isn't said, what is usual.
    var places: ClosedRange<Int>?
    var compact: Locale.Width?
    var isGrouped = true
    var sign = Sign.automatic

    /// When a number has a sign.
    public enum Sign: Sendable, Hashable {
        /// Only if it is less than 0.
        case automatic
        /// Unless it is 0.
        case always
        case never
        /// Amounts below 0 stand in brackets where that is usual.
        case accounting
    }

    /// 1,234.568
    public static let decimal = NumberStyle(kind: .decimal)
    /// 0.42 as 42 %.
    public static let percent = NumberStyle(kind: .percent)
    /// An amount of money.
    /// - Parameter code: Such as "EUR".
    public static func currency(_ code: String) -> Self { NumberStyle(kind: .currency(code)) }
    /// 1.2K
    public static let compact = NumberStyle(kind: .decimal, compact: .short)
    /// With what it counts: 5 km.
    public static func unit(_ u: MeasurementUnit, _ width: Locale.Width = .short) -> Self { NumberStyle(kind: .unit(u, width)) }

    /// How many digits stand after the point.
    public func digits(_ n: Int) -> Self { digits(n...n) }
    public func digits(_ n: ClosedRange<Int>) -> Self { var s = self; s.places = max(n.lowerBound, 0)...max(n.upperBound, 0); return s }
    /// Thousands and millions in short: 1.2K, or in words with ``Locale/Width/wide``.
    public func compact(_ width: Locale.Width = .short) -> Self { var s = self; s.compact = width; return s }
    /// Whether there are signs between thousands.
    public func grouped(_ on: Bool) -> Self { var s = self; s.isGrouped = on; return s }
    public func sign(_ s: Sign) -> Self { var x = self; x.sign = s; return x }
}

/// What can be counted and measured.
public enum MeasurementUnit: Int, Sendable, Hashable, CaseIterable {
    case year, month, week, day, hour, minute, second, millisecond
    case byte, kilobyte, megabyte, gigabyte, terabyte
    case kilometer, meter, centimeter, millimeter, mile, yard, foot, inch
    case kilogram, gram, pound, ounce, celsius, fahrenheit, degree
    case kilometerPerHour, milePerHour, meterPerSecond, liter, milliliter, gallon, kilocalorie, percent

    /// Units of time have three widths, others two.
    func place(_ w: Locale.Width) -> Int { rawValue < 8 ? rawValue * 18 + w.rawValue * 6 : 144 + (rawValue - 8) * 12 + min(w.rawValue, 1) * 6 }
}

/// A number as digits: 0.d₀d₁d₂… times ten to a power.
struct Digits {
    private var all = InlineArray<24, UInt8>(repeating: 0)
    private(set) var count = 0
    var point = 0, isNegative = false

    /// The fewest digits that mean the same number.
    init(_ v: Double) {
        isNegative = v.sign == .minus
        var power = 0, hasPoint = false, isPower = false, isMinus = false
        for c in v.magnitude.description.utf8 {
            switch c {
            case 46: hasPoint = true
            case 101: isPower = true
            case 45: isMinus = true
            case 48...57:
                if isPower { power = power * 10 + Int(c - 48) } else if count > 0 || c != 48 { if count < 24 { all[count] = c - 48; count += 1 }; if !hasPoint { point += 1 } } else if hasPoint { point -= 1 }
            default: break
            }
        }
        point += isMinus ? -power : power
        trim()
    }
    init(_ v: Int) {
        isNegative = v < 0
        var n = v.magnitude, rest = v.magnitude
        while rest > 0 { count += 1; rest /= 10 }
        for i in stride(from: count - 1, through: 0, by: -1) { all[i] = UInt8(n % 10); n /= 10 }
        point = count; trim()
    }
    private mutating func trim() { while count > 0, all[count - 1] == 0 { count -= 1 }; if count == 0 { point = 0 } }
    var isZero: Bool { count == 0 }
    /// How many digits are behind the point.
    var places: Int { max(count - point, 0) }
    /// Rounds to a number of digits after the point, and what is just between two goes to the even one.
    mutating func round(_ places: Int) {
        let n = point + places
        if n >= count { return }
        if n < 0 { count = 0; point = 0; return }
        let d = all[n], isUp = d > 5 || d == 5 && (n + 1 < count || n > 0 && all[n - 1] & 1 == 1)
        count = n
        if isUp {
            while count > 0, all[count - 1] == 9 { count -= 1 }
            if count > 0 { all[count - 1] += 1 } else { all[0] = 1; count = 1; point += 1 }
        }
        trim()
    }
    subscript(_ i: Int) -> UInt8 { i >= 0 && i < count ? all[i] : 0 }
    /// What the rules for plural forms ask for.
    func form(_ rule: Int, places: Int) -> Locale.Plural {
        if rule == 0 { return .other }
        var i = 0, f = 0, t = 0
        for k in 0..<max(min(point, 18), 0) { i = i &* 10 &+ Int(self[k]) }
        var unit = 1.0
        for k in 0..<min(places, 15) { f = f * 10 + Int(self[point + k]); unit *= 10 }
        t = f
        while t > 0, t % 10 == 0 { t /= 10 }
        return LocaleData.cardinal(rule, n: Double(i) + Double(f) / unit, i: i, v: places, f: f, t: t)
    }
}

/// Writes many numbers in the same way. For one, ask the ``Locale``.
///
///     let price = NumberFormatter(locale, .currency("EUR"))
///     for ticket in tickets { price.text(ticket.price) }
public struct NumberFormatter: Sendable {
    /// The signs and digits that numbers are made of, in UTF-8.
    struct Signs: Sendable {
        var digits: [[UInt8]], decimal: [UInt8], group: [UInt8], minus: [UInt8], plus: [UInt8], percent: [UInt8], infinity: [UInt8], nan: [UInt8], isLatin: Bool
        init(_ t: Texts, usesLatinDigits: Bool) {
            let name = t[LocaleData.At.digits] ?? "latn", isLatin = usesLatinDigits || name == "latn", at = isLatin ? LocaleData.At.latinSymbols : LocaleData.At.symbols
            func s(_ i: Int, _ x: String) -> [UInt8] { Array((t[at + i] ?? t[LocaleData.At.latinSymbols + i] ?? x).utf8) }
            digits = ((isLatin ? nil : find(name, in: LocaleData.systems)) ?? "0123456789").unicodeScalars.map { Array(String($0).utf8) }
            decimal = s(0, "."); group = s(1, ","); minus = s(2, "-"); plus = s(3, "+"); percent = s(4, "%"); infinity = s(5, "∞"); nan = s(6, "NaN"); self.isLatin = isLatin
        }
    }
    /// What only has to be looked up once.
    final class Parts: Sendable {
        let texts: Texts, rule: Int, signs: Signs, shape: Shape, symbol: String, places: ClosedRange<Int>, isPercent: Bool
        /// How many digits there are at least in front of the first sign between thousands.
        let leading: Int

        init(_ t: Texts, _ rule: Int, _ style: NumberStyle, usesLatinDigits: Bool) {
            let s = Signs(t, usesLatinDigits: usesLatinDigits), at = s.isLatin ? LocaleData.At.latinStyles : LocaleData.At.numberStyles
            func pattern(_ i: Int) -> String { t[at + i] ?? t[LocaleData.At.latinStyles + i] ?? "#,##0.###" }
            var body = pattern(0), places: ClosedRange<Int>?, symbol = ""
            if case .percent = style.kind { body = pattern(1); isPercent = true } else { isPercent = false }
            if case .currency(let code) = style.kind {
                symbol = place(code, in: LocaleData.currencies).flatMap { t[LocaleData.At.currencies + $0 * 2] } ?? code
                // A letter next to a digit needs room.
                let kind = style.sign == .accounting ? 3 : 2
                body = pattern(kind)
                let isFirst = body.unicodeScalars.first { $0 == "¤" || $0 == "#" || $0 == "0" } == "¤"
                if (isFirst ? symbol.unicodeScalars.last : symbol.unicodeScalars.first)?.properties.isAlphabetic ?? false { body = t[at + kind + 2] ?? body }
                let p = find(code, in: LocaleData.fractions).flatMap { Int($0) } ?? 2
                places = p...p
            }
            texts = t; self.rule = rule; signs = s; self.symbol = symbol; shape = Shape(body)
            self.places = places ?? shape.places
            leading = Int(t[LocaleData.At.digits + 1] ?? "1") ?? 1
        }
    }
    let parts: Parts, style: NumberStyle

    public init(_ locale: Locale, _ style: NumberStyle = .decimal) {
        let f = locale.facts
        self.style = style
        // All that is without a sign of its own is written like the usual numbers.
        switch style.kind {
        case .decimal, .unit: parts = locale.usesLatinDigits ? f.latinNumber : f.number
        default: parts = Parts(f.texts, f.cardinal, style, usesLatinDigits: locale.usesLatinDigits)
        }
    }

    public func text(_ v: Int) -> String { text(Digits(v)) }
    public func text(_ v: Double) -> String {
        let s = parts.signs
        if v.isNaN { return String(decoding: s.nan, as: UTF8.self) }
        if v.isInfinite { return String(decoding: (v < 0 ? s.minus : []) + s.infinity, as: UTF8.self) }
        return text(Digits(v))
    }

    private func text(_ number: Digits) -> String {
        var n = number
        let p = parts, t = p.texts, shape = p.shape
        if p.isPercent, !n.isZero { n.point += 2 }
        var range = style.places ?? p.places, word: (before: String, after: String)?

        // 1,234,567 → 1.2M
        if let w = style.compact {
            for isAgain in [false, true] {
                var x = n
                let e = min(max(x.point - 1, 0), 14), at = LocaleData.At.compact + ((w == .wide ? 12 : 0) + e - 3) * 6
                let usual = e < 3 ? nil : t[at + 5].flatMap { $0 == "0" ? nil : $0 }
                // As many digits stay as the pattern has zeros.
                let cut = usual.map { e + 1 - $0.utf8.prefix { $0 != 59 }.count { $0 == 48 } } ?? 0
                x.point -= cut
                let places = style.places ?? (x.point > 1 ? 0...0 : 0...(x.point == 1 || x.isZero ? 1 : min(2 - x.point, 18))), old = x.point
                x.round(places.upperBound)
                // What becomes 1000 belongs to the next word.
                if x.point > old, !isAgain, !x.isZero { n.round(places.upperBound - cut); continue }
                n = x; range = places
                if let usual {
                    let s = Shape(t.form(at, x.form(p.rule, places: x.places)) ?? usual), plain = (before: s.before, after: s.after)
                    word = number.isNegative ? s.below ?? plain : plain
                }
                break
            }
        }
        n.round(range.upperBound)

        // The sign, and what stands around.
        let s = p.signs, isBelow = number.isNegative && !n.isZero
        var before = shape.before, after = shape.after, sign: [UInt8] = []
        switch style.sign { case .never: break; case .always: sign = n.isZero ? [] : isBelow ? s.minus : s.plus; default: sign = isBelow ? s.minus : [] }
        if let word { before += word.before; after = word.after + after }
        else if isBelow, style.sign != .never, let b = shape.below { before = b.before; after = b.after; if !b.before.utf8.contains(45), !b.after.utf8.contains(45) { sign = [] } }
        var out: [UInt8] = []
        out.reserveCapacity(48)
        func put(_ x: String) {
            var isQuoted = false
            for c in x.utf8 {
                switch c {
                case 39: isQuoted.toggle()
                case 37 where !isQuoted: out += s.percent
                case 45 where !isQuoted: out += sign
                // ¤ is C2 A4.
                case 0xA4 where !isQuoted && out.last == 0xC2: out.removeLast(); out += p.symbol.utf8
                default: out.append(c)
                }
            }
        }
        if !before.utf8.contains(45), !after.utf8.contains(45) { out += sign }
        put(before)

        // Digits, in groups.
        let whole = max(n.point, 0), long = max(whole, shape.least), count = min(max(range.lowerBound, n.places), range.upperBound), first = shape.group.first, second = shape.group.second
        let isGrouped = style.isGrouped && first > 0 && whole >= first + (style.compact != nil ? max(p.leading, 2) : p.leading)
        func put(_ d: UInt8) { if s.isLatin { out.append(48 + d) } else { out += s.digits[Int(d)] } }
        for i in 0..<long {
            let left = long - i
            if isGrouped, i > 0, left == first || left > first && (left - first) % second == 0 { out += s.group }
            put(n[i - long + whole])
        }
        if count > 0 { out += s.decimal; for i in 0..<count { put(n[n.point + i]) } }
        put(after)
        let text = String(decoding: out, as: UTF8.self)
        guard case .unit(let u, let w) = style.kind, let unit = t.form(LocaleData.At.units + u.place(w), n.form(p.rule, places: count)) else { return text }
        return fill(unit, [text])
    }
}

extension Locale {
    /// A number as it is written in the language.
    public func text(_ v: Double, _ style: NumberStyle) -> String { NumberFormatter(self, style).text(v) }
    public func text(_ v: Int, _ style: NumberStyle) -> String { NumberFormatter(self, style).text(v) }
    /// A number with a fixed count of digits after the point.
    public func text(_ v: Double, digits: Int = 0) -> String { text(v, .decimal.digits(digits)) }
    public func text(_ v: Int) -> String { text(v, .decimal) }

    /// The number that somebody has typed, with the digits and signs of the language, or nothing if it isn't one.
    ///
    ///     Locale("de").number("1.234,5")        // 1234.5
    ///     Locale("de").number("12 €")           // nothing
    ///
    /// Digits of the West are understood in every language.
    public func number(_ text: String) -> Double? {
        let s = (usesLatinDigits ? facts.latinNumber : facts.number).signs, blank: (Unicode.Scalar) -> Bool = { $0.properties.isWhitespace || $0.value == 0x200E || $0.value == 0x200F || $0.value == 0x61C }
        func all(_ u: [UInt8]) -> [Unicode.Scalar] { Array(String(decoding: u, as: UTF8.self).unicodeScalars) }
        let decimal = all(s.decimal).first ?? ".", group = all(s.group).first ?? ",", minus = all(s.minus), percent = all(s.percent)
        var plain = "", hasPoint = false, count = 0, sinceGroup = -1, isPercent = false
        for c in text.unicodeScalars {
            if let d = c.properties.numericType == .decimal ? c.properties.numericValue : nil {
                if isPercent { return nil }
                plain += String(Int(d)); count += 1
                if sinceGroup >= 0 { sinceGroup += 1 }
            } else if c == decimal, !hasPoint { plain += "."; hasPoint = true; if sinceGroup >= 0, sinceGroup != 3 { return nil }; sinceGroup = -1
            } else if c == group || blank(group) && blank(c) && count > 0 || (c == "'" || c == "’") && (group == "'" || group == "’") {
                // A sign between thousands has at least two digits behind it, as in India.
                if hasPoint || count == 0 { if blank(c) { continue }; return nil }
                if sinceGroup >= 0, sinceGroup < 2 { return nil }
                sinceGroup = 0
            } else if c == "-" || c == "−" || minus.contains(c) && !blank(c) { if !plain.isEmpty { return nil }; plain = "-"
            } else if c == "+" { if !plain.isEmpty { return nil }
            } else if c == "%" || percent.contains(c) && !blank(c) { if isPercent || count == 0 { return nil }; isPercent = true
            } else if !blank(c) { return nil }
        }
        if count == 0 || sinceGroup >= 0 && sinceGroup != 3 && !(blank(group) && sinceGroup == 0) { return nil }
        return Double(plain).map { isPercent ? $0 / 100 : $0 }
    }
}

/// A pattern such as `#,##0.00 ¤;(#,##0.00 ¤)`.
struct Shape: Sendable {
    var before = "", after = "", least = 1, places = 0...0, group = (first: 0, second: 0)
    var below: (before: String, after: String)?

    init(_ pattern: String) {
        var part = 0, isQuoted = false, sinceGroup = -1, groups: [Int] = [], low = 0, high = 0, isAfterPoint = false, zeros = 0
        var other = ("", ""), isOther = false
        for c in pattern.unicodeScalars {
            if c == "'" { isQuoted.toggle() }
            if !isQuoted {
                if c == ";" { isOther = true; part = 0; continue }
                if c == "#" || c == "0" || c == "," || c == "." {
                    part = 1
                    if isOther { continue }
                    switch c {
                    case ",": if sinceGroup >= 0 { groups.append(sinceGroup) }; sinceGroup = 0
                    case ".": isAfterPoint = true
                    default:
                        if isAfterPoint { high += 1; if c == "0" { low += 1 } } else { if sinceGroup >= 0 { sinceGroup += 1 }; if c == "0" { zeros += 1 } }
                    }
                    continue
                }
            }
            if part == 1 { part = 2 }
            if isOther { if part == 0 { other.0.unicodeScalars.append(c) } else { other.1.unicodeScalars.append(c) } }
            else if part == 0 { before.unicodeScalars.append(c) } else { after.unicodeScalars.append(c) }
        }
        least = max(zeros, 1); places = low...high
        if sinceGroup > 0 { group = (sinceGroup, groups.last ?? sinceGroup) }
        if isOther { below = other }
    }
}
