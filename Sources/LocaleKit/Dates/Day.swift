// LocaleKit/Dates/Day.swift

/// A day, whatever time it is and wherever you are.
///
///     let day = Day(2026, 12, 27)
///     day.weekday                       // 0, a Sunday
///     day + 30
///     day.date(in: .hebrew).month
public struct Day: Hashable, Comparable, Strideable, Sendable {
    /// Days since 1 January 1970.
    public var number: Int
    public init(number: Int) { self.number = number }

    /// A day of the Gregorian calendar, which counts as if it had always been in use. Months and days beyond the end go on in the next
    /// year or month.
    public init(_ year: Int, _ month: Int, _ day: Int) {
        let m = month - 1, y0 = year + (m >= 0 ? m / 12 : (m - 11) / 12), m0 = ((m % 12) + 12) % 12 + 1
        // Years that begin in March have the leap day at their end.
        let y = m0 <= 2 ? y0 - 1 : y0, era = (y >= 0 ? y : y - 399) / 400, i = y - era * 400
        let d = (153 * (m0 > 2 ? m0 - 3 : m0 + 9) + 2) / 5 + day - 1
        number = era * 146_097 + i * 365 + i / 4 - i / 100 + d - 719_468
    }
    /// Year, month and day of the Gregorian calendar.
    public var date: (year: Int, month: Int, day: Int) {
        let z = number + 719_468, era = (z >= 0 ? z : z - 146_096) / 146_097, i = z - era * 146_097
        let y = (i - i / 1460 + i / 36_524 - i / 146_096) / 365, d = i - (365 * y + y / 4 - y / 100), m = (5 * d + 2) / 153
        return (y + era * 400 + (m >= 10 ? 1 : 0), m < 10 ? m + 3 : m - 9, d - (153 * m + 2) / 5 + 1)
    }
    public var year: Int { date.year }
    public var month: Int { date.month }
    public var day: Int { date.day }
    /// 0 is Sunday.
    public var weekday: Int { let w = (number + 4) % 7; return w < 0 ? w + 7 : w }

    public static func < (a: Self, b: Self) -> Bool { a.number < b.number }
    public func distance(to other: Self) -> Int { other.number - number }
    public func advanced(by n: Int) -> Self { Day(number: number + n) }
    public static func + (a: Self, n: Int) -> Self { Day(number: a.number + n) }
    public static func - (a: Self, n: Int) -> Self { Day(number: a.number - n) }
    public static func - (a: Self, b: Self) -> Int { a.number - b.number }

    /// The number of the week in the year that it belongs to.
    /// - Parameters:
    ///   - first: The day that weeks begin with, where 0 is Sunday.
    ///   - least: How many days of the first week have to be in the year. With Monday and 4 these are the weeks of ISO 8601.
    public func week(first: Int = 1, least: Int = 4) -> (year: Int, week: Int) {
        /// The first day of the first week of a year.
        func start(_ y: Int) -> Int { let j = Day(y, 1, 1), before = (j.weekday - first + 7) % 7; return j.number - before + (7 - before >= least ? 0 : 7) }
        var y = year
        if number < start(y) { y -= 1 } else if number >= start(y + 1) { y += 1 }
        return (y, (number - start(y)) / 7 + 1)
    }
    /// Which day of the year it is, from 1.
    public var dayOfYear: Int { number - Day(year, 1, 1).number + 1 }
}

/// A time of day.
public struct Time: Hashable, Comparable, Sendable {
    /// Nanoseconds since midnight.
    public var nanoseconds: Int
    public init(nanoseconds: Int) { self.nanoseconds = nanoseconds }
    public init(_ hour: Int, _ minute: Int = 0, _ second: Int = 0, nanosecond: Int = 0) { nanoseconds = ((hour * 60 + minute) * 60 + second) * 1_000_000_000 + nanosecond }
    public var hour: Int { nanoseconds / 3_600_000_000_000 }
    public var minute: Int { nanoseconds / 60_000_000_000 % 60 }
    public var second: Int { nanoseconds / 1_000_000_000 % 60 }
    public var nanosecond: Int { nanoseconds % 1_000_000_000 }
    public static func < (a: Self, b: Self) -> Bool { a.nanoseconds < b.nanoseconds }
}

/// A day and a time, as a clock on the wall shows them.
public struct Moment: Hashable, Comparable, Sendable {
    public var day: Day, time: Time
    public init(_ day: Day, _ time: Time = Time(0)) { self.day = day; self.time = time }
    public init(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) { self.init(Day(year, month, day), Time(hour, minute, second)) }
    /// The time in Greenwich.
    public init(secondsSince1970 s: Double) {
        let days = (s / 86_400).rounded(.down)
        self.init(Day(number: Int(days)), Time(nanoseconds: min(Int(((s - days * 86_400) * 1e9).rounded()), 86_399_999_999_999)))
    }
    /// The seconds since 1970, if it is a time in Greenwich.
    public var secondsSince1970: Double { Double(day.number) * 86_400 + Double(time.nanoseconds) / 1e9 }
    public static func < (a: Self, b: Self) -> Bool { a.day == b.day ? a.time < b.time : a.day < b.day }
    public func advanced(by d: Duration) -> Self {
        let (s, a) = d.components, n = time.nanoseconds + Int(s % 86_400) * 1_000_000_000 + Int(a / 1_000_000_000), whole = 86_400_000_000_000
        let over = (n >= 0 ? n : n - whole + 1) / whole
        return Moment(day + Int(s / 86_400) + over, Time(nanoseconds: n - over * whole))
    }
}

/// How the clocks of a place differ from those in Greenwich, now and at any time.
///
/// It is made from a file of the time zone database, such as those in `/usr/share/zoneinfo`.
public struct TimeZone: Sendable {
    private let times: [Int], kinds: [UInt8], offsets: [(seconds: Int, isSummer: Bool, name: String)], rule: Rule?
    /// Always the same time.
    public init(secondsFromGreenwich s: Int) { times = []; kinds = []; offsets = [(s, false, "")]; rule = nil }
    public static let greenwich = TimeZone(secondsFromGreenwich: 0)

    /// - Parameter file: What the file contains.
    public init?(file: Span<UInt8>) {
        func number(_ at: Int, _ n: Int) -> Int { var v = file[at] > 127 ? -1 : 0; for i in 0..<n { v = v << 8 | Int(file[at + i]) }; return v }
        func isHead(_ at: Int) -> Bool { at + 44 <= file.count && file[at] == 0x54 && file[at + 1] == 0x5A && file[at + 2] == 0x69 && file[at + 3] == 0x66 }
        guard isHead(0) else { return nil }
        func counts(_ at: Int) -> [Int] { (0..<6).map { number(at + 20 + $0 * 4, 4) } }
        var at = 0, size = 4, c = counts(0)
        guard c.allSatisfy({ $0 >= 0 && $0 < 100_000 }) else { return nil }
        if file[4] >= 50 {
            at = 44 + c[3] * 5 + c[4] * 6 + c[5] + c[2] * 8 + c[1] + c[0]; size = 8
            guard isHead(at) else { return nil }
            c = counts(at)
            guard c.allSatisfy({ $0 >= 0 && $0 < 100_000 }) else { return nil }
        }
        let a = at + 44, b = a + c[3] * size, k = b + c[3], names = k + c[4] * 6, end = names + c[5] + c[2] * (size + 4) + c[1] + c[0]
        guard end <= file.count, c[4] > 0 else { return nil }
        times = (0..<c[3]).map { number(a + $0 * size, size) }
        kinds = (0..<c[3]).map { file[b + $0] }
        offsets = (0..<c[4]).map { i in
            var name = "", n = names + Int(file[k + i * 6 + 5])
            while n < names + c[5], file[n] != 0 { name.unicodeScalars.append(Unicode.Scalar(file[n])); n += 1 }
            return (number(k + i * 6, 4), file[k + i * 6 + 4] != 0, name)
        }
        guard kinds.allSatisfy({ $0 < c[4] }) else { return nil }
        var text = ""
        if size == 8, end < file.count { for i in (end + 1)..<file.count { if file[i] == 10 { break }; text.unicodeScalars.append(Unicode.Scalar(file[i])) } }
        rule = Rule(text)
    }

    /// Seconds to add to the time in Greenwich, whether it is summer time, and its abbreviation, such as "CET".
    /// - Parameter t: Seconds since 1970.
    public func offset(at t: Int) -> (seconds: Int, isSummer: Bool, name: String) {
        if let l = times.last, t >= l, let r = rule { return r.offset(at: t) }
        var a = 0, b = times.count
        while a < b { let m = (a + b) / 2; if times[m] <= t { a = m + 1 } else { b = m } }
        return a > 0 ? offsets[Int(kinds[a - 1])] : rule != nil && times.isEmpty ? rule!.offset(at: t) : offsets.first { !$0.isSummer } ?? offsets[0]
    }
    /// What the clocks show.
    /// - Parameter t: Seconds since 1970.
    public func moment(at t: Double) -> Moment { Moment(secondsSince1970: t + Double(offset(at: Int(t.rounded(.down))).seconds)) }
    /// When clocks show a time, in seconds since 1970. If they do so twice, it is the first time. If they leave it out, it is as much later.
    public func seconds(of m: Moment) -> Double {
        let wall = m.secondsSince1970, w = Int(wall.rounded(.down))
        let before = offset(at: w - 86_400).seconds, after = offset(at: w + 86_400).seconds
        for o in [max(before, after), min(before, after)] where offset(at: w - o).seconds == o { return wall - Double(o) }
        return wall - Double(before)
    }

    /// The rule for the time after the last change in the file, such as `CET-1CEST,M3.5.0,M10.5.0/3`.
    private struct Rule: Sendable {
        var usual = (seconds: 0, name: ""), summer: (seconds: Int, name: String)?, from: [Int] = [], to: [Int] = []
        init?(_ text: String) {
            let s = Array(text.utf8)
            var i = 0
            func name() -> String {
                var n: [UInt8] = []
                if i < s.count, s[i] == 60 { i += 1; while i < s.count, s[i] != 62 { n.append(s[i]); i += 1 }; i += 1 } else { while i < s.count, s[i] | 32 > 96, s[i] | 32 < 123 { n.append(s[i]); i += 1 } }
                return String(decoding: n, as: UTF8.self)
            }
            func number() -> Int { var v = 0; while i < s.count, s[i] >= 48, s[i] < 58 { v = v * 10 + Int(s[i]) - 48; i += 1 }; return v }
            func time() -> Int {
                var sign = 1
                if i < s.count, s[i] == 45 || s[i] == 43 { sign = s[i] == 45 ? -1 : 1; i += 1 }
                var v = number() * 3600
                if i < s.count, s[i] == 58 { i += 1; v += number() * 60; if i < s.count, s[i] == 58 { i += 1; v += number() } }
                return v * sign
            }
            let n = name()
            if n.isEmpty { return nil }
            usual = (-time(), n)
            if i == s.count { return }
            let m = name()
            summer = (i < s.count && s[i] != 44 ? -time() : usual.seconds + 3600, m)
            func day() -> [Int]? {
                guard i < s.count, s[i] == 44 else { return nil }
                i += 1
                var d: [Int]
                if i < s.count, s[i] == 77 { i += 1; d = [0, number()]; i += 1; d.append(number()); i += 1; d.append(number()) }
                else if i < s.count, s[i] == 74 { i += 1; d = [1, number(), 0, 0] } else { d = [2, number(), 0, 0] }
                if i < s.count, s[i] == 47 { i += 1; d.append(time()) } else { d.append(7200) }
                return d
            }
            guard let a = day(), let b = day() else { return nil }
            from = a; to = b
        }
        private func when(_ d: [Int], _ year: Int) -> Int {
            let day: Day
            switch d[0] {
            case 0:
                let first = Day(year, d[1], 1)
                var x = first + (d[3] - first.weekday + 7) % 7 + (d[2] - 1) * 7
                while x.month != d[1] { x = x - 7 }
                day = x
            case 1:
                let isLeap = Day(year, 2, 29).month == 2
                day = Day(year, 1, 1) + (d[1] - (d[1] >= 60 && isLeap ? 0 : 1))
            default: day = Day(year, 1, 1) + d[1]
            }
            return day.number * 86_400 + d[4]
        }
        func offset(at t: Int) -> (seconds: Int, isSummer: Bool, name: String) {
            guard let s = summer else { return (usual.seconds, false, usual.name) }
            let y = Moment(secondsSince1970: Double(t + usual.seconds)).day.year, a = when(from, y) - usual.seconds, b = when(to, y) - s.seconds
            let isSummer = a < b ? t >= a && t < b : t >= a || t < b
            return isSummer ? (s.seconds, true, s.name) : (usual.seconds, false, usual.name)
        }
    }
}
