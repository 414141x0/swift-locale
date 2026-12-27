// LocaleKit/Dates/Calendar.swift

/// A way to count years and months.
public enum Calendar: String, Sendable, Hashable, CaseIterable {
    case gregorian, buddhist, japanese
    /// Taiwan's: year 1 is 1912.
    case roc
    case persian
    /// By the rules of Umm al-Qura, which Saudi Arabia uses.
    case islamic
    /// By a rule with 11 leap years in 30.
    case islamicCivil
    case hebrew, indian, coptic, ethiopic
    /// Those of East Asia, which follow the moon and the sun. They are exact from 1899 to 2101.
    case chinese, dangi

    /// A day as a calendar calls it.
    public struct Date: Hashable, Sendable {
        /// Which age the year belongs to. In most calendars 0, in the Gregorian 1 is after Christ and 0 before, and in the Japanese 232 to 236
        /// are Meiji to Reiwa.
        public var era = 0
        public var year: Int
        /// From 1. In the Hebrew calendar 1 is Tishri, 6 is Adar I and 7 Adar, and in years without Adar I nothing is 6.
        public var month: Int
        public var day: Int
        /// Whether it is the second month with its number, in the calendars of East Asia.
        public var isLeapMonth = false
        /// The year without an era, which goes on evenly. In calendars of East Asia it is that of the Gregorian calendar in which it began.
        public var evenYear: Int
    }

    public func date(of d: Day) -> Date {
        let g = d.date
        switch self {
        case .gregorian: return g.year > 0 ? Date(era: 1, year: g.year, month: g.month, day: g.day, evenYear: g.year) : Date(era: 0, year: 1 - g.year, month: g.month, day: g.day, evenYear: g.year)
        case .buddhist: return Date(year: g.year + 543, month: g.month, day: g.day, evenYear: g.year + 543)
        case .roc: let y = g.year - 1911; return Date(era: y > 0 ? 1 : 0, year: y > 0 ? y : 1 - y, month: g.month, day: g.day, evenYear: y)
        case .japanese:
            for (i, s) in Self.japaneseEras.enumerated().reversed() where d >= s { return Date(era: 232 + i, year: g.year - s.year + 1, month: g.month, day: g.day, evenYear: g.year) }
            return Calendar.gregorian.date(of: d)
        case .chinese, .dangi: return moonDate(d)
        case .hebrew:
            let r = d.number + 2_092_590
            var y = Int((Double(r) * 98_496 / 35_975_351).rounded(.down)) + 1
            while Self.hebrewStart(y) > r { y -= 1 }
            while Self.hebrewStart(y + 1) <= r { y += 1 }
            var m = 1, left = r - Self.hebrewStart(y)
            while left >= days(inMonth: m, year: y) { left -= days(inMonth: m, year: y); m += 1 }
            return Date(year: y, month: m, day: left + 1, evenYear: y)
        default:
            // All others have even years that can be found from a first guess.
            var y = Int((Double(d.number - start(1)) / (self == .islamic || self == .islamicCivil ? 354.367 : 365.2425)).rounded(.down)) + 1
            while start(y) > d.number { y -= 1 }
            while start(y + 1) <= d.number { y += 1 }
            var m = 1, left = d.number - start(y)
            while left >= days(inMonth: m, year: y) { left -= days(inMonth: m, year: y); m += 1 }
            let isBefore = y < 1 && (self == .islamic || self == .islamicCivil)
            return Date(era: self == .ethiopic ? (y > 0 ? 1 : 0) : self == .coptic ? 1 : isBefore ? 1 : 0, year: isBefore ? 1 - y : self == .ethiopic && y < 1 ? y + 5500 : y, month: m, day: left + 1, evenYear: y)
        }
    }

    /// The day with a date. Days beyond the end of a month go on in the next one.
    /// - Parameter year: The even year, see ``Date/evenYear``.
    public func day(year: Int, month: Int, day: Int, isLeapMonth: Bool = false) -> Day {
        switch self {
        case .gregorian, .japanese: return Day(year, month, day)
        case .buddhist: return Day(year - 543, month, day)
        case .roc: return Day(year + 1911, month, day)
        case .chinese, .dangi:
            let t = moon(year), leap = t.leap
            // The month with the number of the leap month comes after the other.
            let i = month - 1 + (leap > 0 && (month > leap || month == leap && isLeapMonth) ? 1 : 0)
            var n = t.start
            for k in 0..<max(i, 0) { n += 29 + (t.lengths >> k & 1) }
            return Day(number: n + day - 1)
        case .hebrew:
            var n = Self.hebrewStart(year) - 2_092_590
            for m in 1..<max(month, 1) { n += days(inMonth: m, year: year) }
            return Day(number: n + day - 1)
        default:
            var n = start(year)
            for m in 1..<max(month, 1) { n += days(inMonth: m, year: year) }
            return Day(number: n + day - 1)
        }
    }

    /// How many months a year has. In the Hebrew calendar they are always numbered up to 13, and the sixth can be empty.
    public func months(inYear y: Int) -> Int { switch self { case .hebrew, .coptic, .ethiopic: 13; case .chinese, .dangi: moon(y).leap > 0 ? 13 : 12; default: 12 } }
    /// How many days a month has. In the calendars of East Asia months are counted with the leap month.
    public func days(inMonth m: Int, year y: Int) -> Int {
        switch self {
        case .gregorian, .japanese: return Day(y, m + 1, 1).number - Day(y, m, 1).number
        case .buddhist: return Calendar.gregorian.days(inMonth: m, year: y - 543)
        case .roc: return Calendar.gregorian.days(inMonth: m, year: y + 1911)
        case .persian: return m <= 6 ? 31 : m < 12 ? 30 : Self.isPersianLeap(y) ? 30 : 29
        case .islamicCivil: return m % 2 == 1 || m == 12 && Self.rest(14 + 11 * y, 30) < 11 ? 30 : 29
        case .islamic: return y >= 1300 && y <= 1600 ? 29 + Int(Self.umalqura[y - 1300] >> UInt32(m - 1) & 1) : Calendar.islamicCivil.days(inMonth: m, year: y)
        case .indian: return m == 1 ? (Day(y + 78, 2, 29).month == 2 ? 31 : 30) : m <= 6 ? 31 : 30
        case .coptic, .ethiopic: return m <= 12 ? 30 : Self.rest(y, 4) == 3 ? 6 : 5
        case .hebrew:
            let length = Self.hebrewStart(y + 1) - Self.hebrewStart(y)
            switch m {
            case 1, 5, 8, 10, 12: return 30
            case 2: return length % 10 == 5 ? 30 : 29
            case 3: return length % 10 == 3 ? 29 : 30
            case 6: return length > 380 ? 30 : 0
            default: return 29
            }
        case .chinese, .dangi: return 29 + (moon(y).lengths >> (m - 1) & 1)
        }
    }
    /// A day some months later. If the month is too short, it is its last day.
    public func day(_ d: Day, adding n: Int) -> Day {
        let x = date(of: d)
        if self == .chinese || self == .dangi {
            var first = d.number - x.day + 1, i = n
            while i > 0 { first += { let y = date(of: Day(number: first)); return days(inMonth: place(y), year: y.evenYear) }(); i -= 1 }
            while i < 0 { let y = date(of: Day(number: first - 1)); first -= days(inMonth: place(y), year: y.evenYear); i += 1 }
            let y = date(of: Day(number: first))
            return Day(number: first + min(x.day, days(inMonth: place(y), year: y.evenYear)) - 1)
        }
        var y = x.evenYear, m = x.month
        for _ in 0..<abs(n) {
            repeat { m += n > 0 ? 1 : -1; if m > months(inYear: y) { m = 1; y += 1 } else if m < 1 { y -= 1; m = months(inYear: y) } } while days(inMonth: m, year: y) == 0
        }
        return day(year: y, month: m, day: min(x.day, days(inMonth: m, year: y)))
    }
    private func place(_ d: Date) -> Int { let l = moon(d.evenYear).leap; return d.month + (l > 0 && (d.month > l || d.isLeapMonth) ? 1 : 0) }

    // MARK: Rules

    static let japaneseEras = [Day(1868, 10, 23), Day(1912, 7, 30), Day(1926, 12, 25), Day(1989, 1, 8), Day(2019, 5, 1)]
    private static let umalqura = numbers(MoonData.umalqura), chineseYears = numbers(MoonData.chinese), dangiYears = numbers(MoonData.dangi)
    private static func rest(_ a: Int, _ b: Int) -> Int { let r = a % b; return r < 0 ? r + b : r }
    private static func down(_ a: Int, _ b: Int) -> Int { (a - rest(a, b)) / b }
    /// Eight years in 33, but the sun is later than that in some of them, up to the year 2526.
    private static let latePersian: Set<Int> = [1502, 1601, 1634, 1667, 1700, 1733, 1766, 1799, 1832, 1865, 1898, 1931, 1964, 1997, 2030, 2059, 2063, 2096, 2129, 2158, 2162, 2191, 2195, 2224, 2228, 2257, 2261,
                                                2290, 2294, 2323, 2327, 2356, 2360, 2389, 2393, 2422, 2426, 2455, 2459, 2488, 2492, 2521, 2525]
    private static func isPersianLeap(_ y: Int) -> Bool { latePersian.contains(y) ? false : latePersian.contains(y - 1) || rest(25 * y + 11, 33) < 8 }

    /// The first day of a year, in days since 1970.
    private func start(_ y: Int) -> Int {
        switch self {
        case .persian:
            // Eight leap years in 33.
            let c = Self.down(y - 1, 33), i = Self.rest(y - 1, 33)
            var n = c * (33 * 365 + 8) + i * 365
            for k in 0..<i where Self.rest(25 * (c * 33 + 1 + k) + 11, 33) < 8 { n += 1 }
            return n - 492_268 - (Self.latePersian.contains(y - 1) ? 1 : 0)
        case .islamicCivil: return 354 * (y - 1) + Self.down(3 + 11 * y, 30) - 492_148
        case .islamic:
            guard y >= 1300, y <= 1601 else { return Calendar.islamicCivil.start(y) }
            return Self.umalquraStarts[y - 1300]
        case .indian: return Day(y + 78, 3, Day(y + 78, 2, 29).month == 2 ? 21 : 22).number
        case .coptic: return 365 * (y - 1) + Self.down(y, 4) - 615_558
        case .ethiopic: return 365 * (y - 1) + Self.down(y, 4) - 716_367
        default: return Day(y, 1, 1).number
        }
    }
    private static let umalquraStarts: [Int] = {
        var all = [-31_826]
        for b in umalqura { all.append(all[all.count - 1] + 348 + b.nonzeroBitCount) }
        return all
    }()
    /// The first day of a Hebrew year, in days since the first.
    private static func hebrewStart(_ y: Int) -> Int {
        func months(_ y: Int) -> Int { down(235 * y - 234, 19) }
        func raw(_ y: Int) -> Int {
            let m = months(y), parts = 12_084 + 13_753 * m, d = 29 * m + down(parts, 25_920)
            return rest(3 * (d + 1), 7) < 3 ? d + 1 : d
        }
        let a = raw(y - 1), b = raw(y), c = raw(y + 1)
        return b + (c - b == 356 ? 2 : b - a == 382 ? 1 : 0)
    }

    /// When a year of the moon begins, which month is a leap month (the one after it has the same number), and which months have 30 days.
    private func moon(_ y: Int) -> (start: Int, leap: Int, lengths: Int) {
        if y >= 1899, y <= 2101 {
            let t = self == .dangi ? Self.dangiYears : Self.chineseYears, a = Int(t[(y - 1899) * 2])
            return (Day(y, 1, 1).number + a >> 4, a & 15, Int(t[(y - 1899) * 2 + 1]))
        }
        // Beyond the table by the middle motion of the moon and the sun. It can be a day or a month off.
        let month = 29.530588861, term = 365.24219 / 12
        func begin(_ y: Int) -> Int {
            // The month in which the sun enters Pisces, about 19 February, begins the year.
            let rain = Double(Day(y, 2, 19).number), n = ((rain - 13_535.6) / month).rounded(.down)
            return Int((n * month + 13_535.6).rounded(.down))
        }
        let a = begin(y), b = begin(y + 1)
        var lengths = 0, leap = 0, at = Double(a)
        let n = Int((Double(b - a) / month).rounded())
        for i in 0..<n {
            let next = i == n - 1 ? Double(b) : (Double(a) + Double(b - a) * Double(i + 1) / Double(n)).rounded()
            if next - at > 29.5 { lengths |= 1 << i }
            // A month without a middle of a sign of the sun is a leap month.
            let first = Double(Day(y, 2, 19).number)
            if n == 13, leap == 0, i > 0, ((at - first) / term).rounded(.up) * term + first >= next { leap = i }
            at = next
        }
        if n == 13, leap == 0 { leap = 12 }
        return (a, leap, lengths)
    }
    private func moonDate(_ d: Day) -> Date {
        var y = d.year
        if moon(y).start > d.number { y -= 1 }
        let t = moon(y)
        var left = d.number - t.start, i = 0
        while left >= 29 + (t.lengths >> i & 1) { left -= 29 + (t.lengths >> i & 1); i += 1 }
        let isLeap = t.leap > 0 && i == t.leap
        return Date(year: Self.rest(y - 4, 60) + 1, month: t.leap > 0 && i >= t.leap ? i : i + 1, day: left + 1, isLeapMonth: isLeap, evenYear: y)
    }
}

extension Day {
    /// What a calendar calls it.
    public func date(in calendar: Calendar) -> Calendar.Date { calendar.date(of: self) }
}
