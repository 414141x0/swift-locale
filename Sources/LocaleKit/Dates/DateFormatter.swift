// LocaleKit/Dates/DateFormatter.swift

/// Writes many dates in the same way. For one, ask the ``Locale``.
///
///     let short = DateFormatter(locale, .dateTime.day().month())
///     for photo in photos { short.text(photo.day) }
public struct DateFormatter: Sendable {
    private enum Part: Sendable { case text(String), field(UInt8, Int) }
    private let parts: [Part], texts: Texts, calendar: Calendar, digits: [[UInt8]], plain: Bool
    private let firstWeekday: Int, minimalDays: Int, isEastAsian: Bool, base: String, minus: [UInt8]
    /// The pattern, with the letters of Unicode.
    public let pattern: String

    public init(_ locale: Locale, _ style: DateStyle) { self.init(locale, pattern: Patterns(locale).pattern(style)) }
    /// - Parameter pattern: A pattern of Unicode, such as "yyyy-MM-dd". It is the same in every language, so prefer a ``DateStyle``.
    public init(_ locale: Locale, pattern: String) {
        self.pattern = pattern; texts = locale.texts; calendar = locale.calendar
        let s = (locale.usesLatinDigits ? locale.facts.latinNumber : locale.facts.number).signs, r = locale.region
        digits = s.digits; plain = s.isLatin; minus = s.minus
        firstWeekday = r.firstWeekday; minimalDays = r.minimalDays; base = locale.base
        isEastAsian = calendar == .chinese || calendar == .dangi
        var all: [Part] = [], text = "", isQuoted = false
        let u = Array(pattern.unicodeScalars)
        var i = 0
        while i < u.count {
            let c = u[i]
            if c == "'" {
                if i + 1 < u.count, u[i + 1] == "'" { text += "'"; i += 2; continue }
                isQuoted.toggle(); i += 1; continue
            }
            if !isQuoted, c.isASCII, c.properties.isAlphabetic {
                var n = 1
                while i + n < u.count, u[i + n] == c { n += 1 }
                if !text.isEmpty { all.append(.text(text)); text = "" }
                all.append(.field(UInt8(c.value), n)); i += n; continue
            }
            text.unicodeScalars.append(c); i += 1
        }
        if !text.isEmpty { all.append(.text(text)) }
        parts = all
    }

    public func text(_ d: Day) -> String { text(Moment(d)) }
    public func text(_ t: Time) -> String { text(Moment(Day(number: 0), t)) }
    /// - Parameter offset: How far the clocks are ahead of Greenwich, in seconds, for patterns that say so.
    public func text(_ m: Moment, offset: Int = 0) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(64)
        let d = calendar.date(of: m.day)
        for p in parts { switch p { case .text(let s): out += s; case .field(let c, let n): put(c, n, m, d, offset, &out) } }
        return String(decoding: out, as: UTF8.self)
    }

    private func put(_ v: Int, _ least: Int, _ out: inout [UInt8]) {
        var v = v
        if v < 0 { out += minus; v = -v }
        var unit = 1, count = 1
        while v / unit >= 10 { unit *= 10; count += 1 }
        for _ in 0..<max(least - count, 0) { out += digits[0] }
        while unit > 0 { if plain { out.append(48 + UInt8(v / unit % 10)) } else { out += digits[v / unit % 10] }; unit /= 10 }
    }
    private func put(_ c: UInt8, _ n: Int, _ m: Moment, _ d: Calendar.Date, _ offset: Int, _ out: inout [UInt8]) {
        typealias At = LocaleData.At
        /// Which of three widths: names, short names or letters.
        let width = n == 4 ? 0 : n == 5 ? 2 : 1
        func name(_ at: Int, _ alone: Int? = nil) -> String { alone.flatMap { texts[$0] } ?? texts[at] ?? "" }
        switch c {
        case 71: out += era(d, width)
        case 121, 117, 114, 89, 85:
            if c == 85 || c == 121 && isEastAsian { if n > 2 && c == 121 { put(d.year, n, &out) } else { out += texts[At.cycles + d.year - 1] ?? "" }; return }
            let y = c == 121 ? d.year : c == 89 ? m.day.week(first: firstWeekday, least: minimalDays).year : c == 114 ? (isEastAsian ? d.evenYear : m.day.year) : d.evenYear
            if n == 2 { put(y % 100, 2, &out) } else { put(y, n, &out) }
        case 77, 76:
            if n < 3, !isEastAsian { put(d.month, n, &out); return }
            out += month(d, min(n, 5), c == 76)
        case 81, 113:
            let q = (d.month - 1) / 3
            if n < 3 { put(q + 1, n, &out) } else { out += name(At.quarters + width * 4 + q, c == 113 ? At.quartersAlone + width * 4 + q : nil) }
        case 100: put(d.day, n, &out)
        case 68: put(m.day - calendar.day(year: d.evenYear, month: 1, day: 1) + 1, n, &out)
        case 70: put((d.day - 1) / 7 + 1, n, &out)
        case 119: put(m.day.week(first: firstWeekday, least: minimalDays).week, n, &out)
        case 87:
            let first = m.day - (d.day - 1), before = (first.weekday - firstWeekday + 7) % 7
            put((d.day - 1 + before) / 7 + (7 - before >= minimalDays ? 1 : 0), n, &out)
        case 69, 101, 99:
            let w = m.day.weekday
            if c != 69, n < 3 { put((w - firstWeekday + 7) % 7 + 1, n, &out); return }
            // Six letters mean the shortest names that can still be told apart.
            let k = (n >= 6 ? 3 : width) * 7 + w
            out += name(At.days + k, c == 99 ? At.daysAlone + k : nil)
        case 97, 98, 66:
            let w = (n == 4 ? 0 : n == 5 ? 2 : 1) * 12, h = m.time.hour
            if c == 66, let s = texts[At.periods + w + dayPart(m.time)] ?? texts[At.periods + 12 + dayPart(m.time)] { out += s; return }
            if c == 98, m.time.minute == 0, h == 0 || h == 12, let s = texts[At.periods + w + (h == 12 ? 2 : 3)] { out += s; return }
            out += texts[At.periods + w + (h < 12 ? 0 : 1)] ?? texts[At.periods + 12 + (h < 12 ? 0 : 1)] ?? ""
        case 72: put(m.time.hour, n, &out)
        case 104: put((m.time.hour + 11) % 12 + 1, n, &out)
        case 75: put(m.time.hour % 12, n, &out)
        case 107: put((m.time.hour + 23) % 24 + 1, n, &out)
        case 109: put(m.time.minute, n, &out)
        case 115: put(m.time.second, n, &out)
        case 83:
            var v = m.time.nanosecond
            for _ in 0..<max(9 - n, 0) { v /= 10 }
            put(v, n, &out)
        case 122, 118, 79, 86: out += zone(offset, isLong: n >= 4)
        case 90, 88, 120:
            if c == 88 && offset == 0 || c == 90 && n == 5 && offset == 0 { out += "Z"; return }
            if c == 90, n == 4 { out += zone(offset, isLong: true); return }
            let a = Int(offset.magnitude), hasColon = c == 90 ? n == 5 : n == 3 || n == 5
            func two(_ v: Int) { out += v < 10 ? "0" : ""; out += String(v) }
            out += offset < 0 ? "-" : "+"; two(a / 3600)
            if c != 90, n == 1, a % 3600 == 0 { return }
            if hasColon { out += ":" }
            two(a / 60 % 60)
        default: break
        }
    }
    private func zone(_ offset: Int, isLong: Bool) -> String {
        let t = LocaleData.At.zones
        if offset == 0 { return texts[t + 2] ?? "GMT" }
        // The form is "+HH:mm;-HH:mm".
        let forms = (texts[t] ?? "+HH:mm;-HH:mm").split(separator: ";"), f = forms.count > 1 ? forms[offset < 0 ? 1 : 0] : "+HH:mm", a = Int(offset.magnitude)
        var out: [UInt8] = [], i = f.startIndex
        while i < f.endIndex {
            let c = f[i]
            if c == "H" { put(a / 3600, isLong && has(f, "HH") ? 2 : 1, &out); while i < f.endIndex, f[i] == "H" { i = f.index(after: i) }; if !isLong, a % 3600 == 0 { break }; continue }
            if c == "m" { put(a / 60 % 60, 2, &out); while i < f.endIndex, f[i] == "m" { i = f.index(after: i) }; continue }
            out += String(c); i = f.index(after: i)
        }
        return fill(texts[t + 1] ?? "GMT{0}", [String(decoding: out, as: UTF8.self)])
    }
    /// Morning, afternoon, evening or night, by what is said around that hour.
    private func dayPart(_ t: Time) -> Int {
        guard let r = find(base, in: LocaleData.dayParts) else { return t.hour < 12 ? 0 : 1 }
        for p in r.split(separator: " ") {
            let x = p.split { $0 == ":" || $0 == "-" }
            guard x.count > 1, let k = Int(x[0]), let a = Int(x[1]) else { continue }
            if x.count == 2 { if t.minute == 0, t.hour == a % 24 { return k }; continue }
            guard let b = Int(x[2]) else { continue }
            if a < b ? t.hour >= a && t.hour < b : t.hour >= a || t.hour < b { return k }
        }
        return t.hour < 12 ? 0 : 1
    }
    private func era(_ d: Calendar.Date, _ w: Int) -> String {
        typealias At = LocaleData.At
        let (at, n, i): (Int, Int, Int) = switch calendar {
        case .gregorian: (At.eras, 2, d.era); case .buddhist: (At.buddhistEras, 1, 0); case .roc: (At.rocEras, 2, d.era); case .persian: (At.persianEras, 1, 0)
        case .japanese: d.era < 2 ? (At.eras, 2, d.era) : (At.japaneseEras, 5, d.era - 232)
        case .islamic, .islamicCivil: (At.islamicEras, 2, d.era); case .hebrew: (At.hebrewEras, 1, 0); case .indian: (At.indianEras, 1, 0)
        case .coptic: (At.copticEras, 1, 0); case .ethiopic: (At.ethiopicEras, 2, d.era); case .chinese: (At.chineseEras, 1, 0); case .dangi: (At.dangiEras, 1, 0)
        }
        return texts[at + w * n + i] ?? texts[at + n + i] ?? ""
    }
    private func month(_ d: Calendar.Date, _ n: Int, _ isAlone: Bool) -> String {
        typealias At = LocaleData.At
        let w = n == 4 ? 0 : n == 5 ? 2 : 1, i = d.month - 1
        let own: (Int, Int)? = switch calendar {
        case .gregorian, .buddhist, .japanese, .roc: nil
        case .persian: (At.persianMonths, 12); case .islamic, .islamicCivil: (At.islamicMonths, 12); case .hebrew: (At.hebrewMonths, 13); case .indian: (At.indianMonths, 12)
        case .coptic: (At.copticMonths, 13); case .ethiopic: (At.ethiopicMonths, 13); case .chinese: (At.chineseMonths, 12); case .dangi: (At.dangiMonths, 12)
        }
        var s: String
        if let (at, k) = own {
            if n == 5 || n < 3 { var u: [UInt8] = []; put(d.month, 1, &u); s = String(decoding: u, as: UTF8.self) }
            else if calendar == .hebrew, d.month == 7, calendar.days(inMonth: 6, year: d.evenYear) > 0 { s = texts[at + 26 + w] ?? texts[at + 26] ?? "" }
            else { s = texts[at + min(w, 1) * k + i] ?? texts[at + i] ?? "" }
        } else { s = (isAlone ? texts[At.monthsAlone + w * 12 + i] : nil) ?? texts[At.months + w * 12 + i] ?? "" }
        if d.isLeapMonth { s = fill(texts[At.leapMonths + w] ?? texts[At.leapMonths + 1] ?? "{0}bis", [s]) }
        return s
    }
}

/// Texts among bytes.
private func += (a: inout [UInt8], b: String) { a += b.utf8 }

extension Locale {
    /// A day as it is written in the language.
    public func text(_ d: Day, _ style: DateStyle = .medium) -> String { DateFormatter(self, style).text(d) }
    public func text(_ t: Time, _ style: DateStyle = .time(.short)) -> String { DateFormatter(self, style).text(t) }
    public func text(_ m: Moment, _ style: DateStyle = .medium.time(.short)) -> String { DateFormatter(self, style).text(m) }
    /// A point in time, as the clocks of a place show it.
    /// - Parameter t: Seconds since 1970.
    public func text(at t: Double, in zone: TimeZone, _ style: DateStyle = .medium.time(.short)) -> String {
        DateFormatter(self, style).text(zone.moment(at: t), offset: zone.offset(at: Int(t.rounded(.down))).seconds)
    }
    /// Two days, with what they have in common only once: "Dec 27 – 30, 2026".
    public func text(_ a: Day, to b: Day, _ style: DateStyle = .medium) -> String { text(Moment(a), to: Moment(b), style) }
    public func text(_ a: Moment, to b: Moment, _ style: DateStyle = .medium.time(.short)) -> String {
        let x = calendar.date(of: a.day), y = calendar.date(of: b.day), patterns = Patterns(self)
        // The largest part that differs.
        let largest: Character = x.era != y.era ? "G" : x.evenYear != y.evenYear ? "y" : x.month != y.month ? "M" : x.day != y.day ? "d" : (a.time.hour < 12) != (b.time.hour < 12) ? "a" : a.time.hour != b.time.hour ? "h" : "m"
        let isDate = "GyMd".contains(largest)
        var style = style
        if !style.parts.isEmpty {
            // What tells them apart has to be there.
            let f = Fields(style.parts, isComplete: false)
            if isDate, f.only(Fields.date).isEmpty { style.parts = "yMd" + style.parts } else if largest == "y", f.kinds[1] == 0, f.kinds[3] != 0 { style.parts = "y" + style.parts }
        }
        let f = DateFormatter(self, style), first = f.text(a), last = f.text(b)
        if first == last { return first }
        let shape = Fields(f.pattern), hasTime = shape.kinds[11] != 0
        if calendar == .gregorian, isDate != hasTime, isDate || shape.only(Fields.date).isEmpty {
            let parts = !style.parts.isEmpty ? Fields(patterns.usual(style.parts)) : isDate ? Fields(["yMMMMEEEEd", "yMMMMd", "yMMMd", "yMd"][style.date?.rawValue ?? 2]) : shape
            if let (l, r) = patterns.interval(parts, largest) { return DateFormatter(self, pattern: l).text(a) + DateFormatter(self, pattern: r).text(b) }
        }
        return fill(texts[LocaleData.At.intervals] ?? "{0} – {1}", [first, last])
    }

    /// How near something is in time: "yesterday", "in 3 weeks".
    /// - Parameters:
    ///   - n: Below 0 it is over.
    ///   - unit: Time units from ``MeasurementUnit/year`` to ``MeasurementUnit/second``.
    ///   - isNumeric: Whether it is "1 day ago" instead of "yesterday".
    public func relative(_ n: Int, _ unit: MeasurementUnit, width: Width = .wide, isNumeric: Bool = false) -> String {
        let order: [MeasurementUnit] = [.year, .month, .month, .week, .day, .hour, .minute, .second]
        guard let k = order.firstIndex(of: unit) else { return "" }
        let at = LocaleData.At.near + (k == 1 ? 2 : k) * 51 + width.rawValue * 17
        if !isNumeric, (-2...2).contains(n), n == 0 || k < 5, let s = texts[at + n + 2] { return s }
        let form = plural(n)
        return fill(texts.form(at + (n < 0 ? 5 : 11), form) ?? "{0}", [text(Int(n.magnitude))])
    }
    /// How far a moment is from another one, in the largest unit that fits.
    public func text(_ m: Moment, relativeTo now: Moment, width: Width = .wide) -> String {
        let s = m.secondsSince1970 - now.secondsSince1970, a = s.magnitude
        if a < 45 { return relative(0, .second, width: width) }
        if a < 45 * 60 { return relative(Int((s / 60).rounded()), .minute, width: width) }
        if a < 22 * 3600 { return relative(Int((s / 3600).rounded()), .hour, width: width) }
        let days = m.day - now.day
        if abs(days) < 7 { return relative(days, .day, width: width) }
        if abs(days) < 28 { return relative(Int((Double(days) / 7).rounded()), .week, width: width) }
        let x = m.day.date, y = now.day.date, months = (x.year - y.year) * 12 + x.month - y.month
        if abs(months) < 12 { return relative(months == 0 ? (days < 0 ? -1 : 1) : months, .month, width: width) }
        return relative(x.year - y.year, .year, width: width)
    }
    /// How long something takes: "2 hours, 5 minutes".
    /// - Parameter count: How many units at most.
    public func text(_ d: Duration, width: Width = .short, count: Int = 2) -> String {
        var left = abs(Double(d.components.seconds)), all: [String] = []
        for (u, n) in [(MeasurementUnit.day, 86_400.0), (.hour, 3600), (.minute, 60), (.second, 1)] {
            let v = (left / n).rounded(.down)
            left -= v * n
            if v > 0 || u == .second && all.isEmpty { all.append(text(v, .unit(u, width))) } else if !all.isEmpty { break }
            if all.count == count { break }
        }
        return text(all, .unit, width: width)
    }
}
