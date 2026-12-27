import Foundation
import Testing
import LocaleKit

typealias Locale = LocaleKit.Locale
typealias Calendar = LocaleKit.Calendar

@Suite struct NumberTests {
    @Test("A sample of CLDR's test") func conformance() throws {
        for l in try lines("numbers.tsv") {
            let c = l.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            let style: NumberStyle = c[1] == "percent" ? .percent.digits(0...6) : c[2] == "short" ? .compact : c[2] == "long" ? .decimal.compact(.wide) : .decimal.digits(0...6)
            #expect(Locale(c[0]).text(Double(c[3])!, style) == c[4], "\(l)")
        }
    }
    @Test(arguments: [
        ("en", 1234.5, NumberStyle.currency("USD"), "$1,234.50"), ("de", 1234.5, .currency("EUR"), "1.234,50\u{A0}€"), ("de-CH", -1234.5, .currency("CHF"), "CHF-1'234.50"),
        ("en", -5, .currency("USD").sign(.accounting), "($5.00)"), ("ja", 1234.5, .currency("JPY"), "￥1,234"), ("en", 1.5, .currency("KWD"), "KWD\u{A0}1.500"),
        ("hi", 1234567, .decimal, "12,34,567"), ("es", 1234, .decimal, "1234"), ("es", 12345, .decimal, "12.345"), ("en", 0.256, .percent.digits(1), "25.6%"),
        ("en", 999_999, .compact, "1M"), ("en", 1234, .decimal.compact(.wide), "1.2 thousand"), ("ja", 12345, .compact, "1.2万"), ("en", 5, .decimal.sign(.always), "+5"),
        ("en", 1234.5, .decimal.grouped(false).digits(2), "1234.50"), ("en", 2.5, .decimal.digits(0), "2"), ("en", 3.5, .decimal.digits(0), "4"),
        ("en", 1, .unit(.kilometer, .wide), "1 kilometer"), ("en", 5, .unit(.kilometer, .wide), "5 kilometers"), ("ru", 3, .unit(.hour, .wide), "3 часа"), ("ru", 5, .unit(.hour, .wide), "5 часов"),
    ]) func styles(_ l: String, _ v: Double, _ s: NumberStyle, _ text: String) { #expect(Locale(l).text(v, s) == text) }
    @Test func digits() {
        var ar = Locale("ar-EG")
        #expect(ar.text(1234.5, .decimal) == "١٬٢٣٤٫٥")
        ar.usesLatinDigits = true
        #expect(ar.text(12) == "12")
        #expect(Locale("en").text(.nan, .decimal) == "NaN" && Locale("en").text(-.infinity, .decimal) == "-∞")
        #expect(Locale("en").text(Int.min) == "-9,223,372,036,854,775,808")
    }
    @Test func reading() {
        #expect(Locale("en").number("1,234.5") == 1234.5)
        #expect(Locale("de").number("1.234,5") == 1234.5)
        #expect(Locale("fr").number("1 234,5") == 1234.5)
        #expect(Locale("de-CH").number("1'234.5") == 1234.5)
        #expect(Locale("hi").number("12,34,567") == 1234567)
        #expect(Locale("ar-EG").number("-١٬٢٣٤٫٥") == -1234.5)
        #expect(Locale("en").number("42%") == 0.42)
        for s in ["", "-", "12 €", "1.2.3", "1,2", "a"] { #expect(Locale("en").number(s) == nil, "\(s)") }
        for l in ["en", "de", "fr", "ar-EG", "fa", "sv", "hi", "bn", "pl"] {
            let x = Locale(l)
            for v in [0, 1, -1234.5, 1234567.25, 0.125] { #expect(x.number(x.text(v, .decimal)) == v, "\(l) \(v)") }
        }
    }
    @Test func plurals() {
        #expect([0, 1, 2, 5, 21, 11].map { Locale("ru").plural($0) } == [.many, .one, .few, .many, .one, .many])
        #expect([0, 1, 2, 3, 11, 100].map { Locale("ar").plural($0) } == [.zero, .one, .two, .few, .many, .other])
        #expect([1, 2, 3, 4, 11, 21].map { Locale("en").ordinal($0) } == [.one, .two, .few, .other, .other, .one])
        #expect(Locale("fr").plural(0) == .one && Locale("pt-PT").plural(0) == .other && Locale("pt-BR").plural(0) == .one)
    }
}

@Suite struct DateTests {
    @Test("A sample of CLDR's test") func conformance() throws {
        for l in try lines("dates.tsv") {
            let c = l.split(separator: "\t").map(String.init)
            var x = Locale(c[0])
            x.calendar = c[1] == "islamic-civil" ? .islamicCivil : try #require(Calendar(rawValue: c[1]))
            #expect(DateFormatter(x, .parts(c[2])).pattern == c[3], "\(l)")
        }
    }
    static let day = Day(2026, 12, 27), moment = Moment(2026, 12, 27, 18, 5)
    @Test(arguments: [
        ("en", DateStyle.full, "Sunday, December 27, 2026"), ("de", .long, "27. Dezember 2026"), ("ja", .full, "2026年12月27日日曜日"), ("en-GB", .short, "27/12/2026"),
        ("fr", .dateTime.weekday(.wide).day().month(.wide), "dimanche 27 décembre"), ("en", .dateTime.month().day(), "Dec 27"), ("ko", .dateTime.year().month(.wide), "2026년 12월"),
        ("pl", .dateTime.month(.wide), "grudzień"), ("pl", .dateTime.day().month(.wide), "27 grudnia"), ("fi", .dateTime.weekday(.wide), "sunnuntai"),
        ("en", .dateTime.quarter(.wide).year(), "4th quarter 2026"), ("de", .dateTime.week(), "52"), ("en", .dateTime.week(), "1"),
    ]) func days(_ l: String, _ s: DateStyle, _ text: String) { #expect(Locale(l).text(Self.day, s) == text) }
    @Test func times() {
        var en = Locale("en")
        #expect(en.text(Self.moment, .long.time(.short)) == "December 27, 2026 at 6:05\u{202F}PM")
        #expect(en.text(Self.moment, .long.time(.short, isPhrase: false)) == "December 27, 2026, 6:05\u{202F}PM")
        #expect(en.text(Self.moment, .dateTime.hour().minute()) == "6:05\u{202F}PM")
        en.hourCycle = .twentyFour
        #expect(en.text(Self.moment.time) == "18:05")
        #expect(Locale("de").text(Time(9, 5)) == "09:05")
        #expect(Locale("de").text(Time(9, 5, 7, nanosecond: 120_000_000), .dateTime.minute().second().fraction(digits: 2)) == "05:07,12")
    }
    @Test func calendars() {
        func text(_ l: String, _ c: Calendar) -> String { var x = Locale(l); x.calendar = c; return x.text(Self.day, .long) }
        #expect(text("en", .hebrew) == "17 Tevet 5787" && text("ja", .japanese) == "令和8年12月27日" && text("th", .buddhist) == "27 ธันวาคม พ.ศ. 2569" || text("th", .buddhist) == "27 ธันวาคม 2569")
        #expect(text("en", .chinese) == "Eleventh Month 19, 2026(bing-wu)")
        #expect(Locale("fa").calendar == .persian && Locale("th").calendar == .buddhist && Locale("en").calendar == .gregorian)
        #expect(Day(2023, 3, 25).date(in: .chinese).isLeapMonth && Day(2023, 3, 25).date(in: .chinese).month == 2)
        #expect(Day(2024, 3, 20).date(in: .persian) == Calendar.persian.date(of: Calendar.persian.day(year: 1403, month: 1, day: 1)))
    }
    /// The system knows these calendars too.
    @Test(arguments: [(Calendar.persian, Foundation.Calendar.Identifier.persian), (.islamic, .islamicUmmAlQura), (.islamicCivil, .islamicCivil), (.hebrew, .hebrew), (.indian, .indian), (.coptic, .coptic),
                      (.ethiopic, .ethiopicAmeteMihret), (.chinese, .chinese), (.dangi, .dangi), (.gregorian, .gregorian), (.buddhist, .buddhist), (.roc, .republicOfChina)])
    func system(_ c: Calendar, _ id: Foundation.Calendar.Identifier) {
        var f = Foundation.Calendar(identifier: id)
        f.timeZone = .gmt
        for d in stride(from: -25_800, to: 48_000, by: 97) {
            let x = c.date(of: Day(number: d)), y = f.dateComponents([.year, .month, .day, .isLeapMonth, .weekday], from: Date(timeIntervalSince1970: Double(d) * 86_400))
            #expect(x.year == y.year && x.month == y.month && x.day == y.day && x.isLeapMonth == (y.isLeapMonth ?? false) && Day(number: d).weekday + 1 == y.weekday, "\(d)")
            #expect(c.day(year: x.evenYear, month: x.month, day: x.day, isLeapMonth: x.isLeapMonth) == Day(number: d))
        }
    }
    @Test func arithmetic() {
        #expect(Calendar.gregorian.day(Day(2026, 1, 31), adding: 1) == Day(2026, 2, 28))
        #expect(Calendar.gregorian.day(Day(2026, 1, 31), adding: -11) == Day(2025, 2, 28))
        #expect(Day(2024, 14, 1) == Day(2025, 2, 1) && Day(2024, 0, 1) == Day(2023, 12, 1))
        #expect(Day(2026, 12, 27).week() == (2026, 52) && Day(2027, 1, 1).week() == (2026, 53) && Day(2024, 12, 30).week() == (2025, 1))
        #expect(Day(2024, 12, 31).dayOfYear == 366)
        #expect(Moment(2026, 12, 31, 23, 30).advanced(by: .seconds(3600)) == Moment(2027, 1, 1, 0, 30))
        #expect(Moment(2026, 1, 1, 0, 30).advanced(by: .seconds(-3600)) == Moment(2025, 12, 31, 23, 30))
        #expect(Moment(secondsSince1970: -1).day == Day(1969, 12, 31))
        for d in [Calendar.hebrew, .chinese] { for n in [1, 5, 13, -1, -14] { #expect(d.day(d.day(Day(2023, 5, 3), adding: n), adding: -n).distance(to: Day(2023, 5, 3)).magnitude <= 1) } }
    }
    @Test func spans() {
        let en = Locale("en"), de = Locale("de")
        #expect(en.text(Day(2026, 12, 27), to: Day(2026, 12, 30)) == "Dec 27\u{2009}–\u{2009}30, 2026")
        #expect(de.text(Day(2026, 11, 27), to: Day(2026, 12, 3), .long) == "27. November\u{2009}–\u{2009}3. Dezember 2026")
        #expect(en.text(Moment(2026, 12, 27, 9), to: Moment(2026, 12, 27, 14, 30), .time(.short)) == "9:00\u{202F}AM\u{2009}–\u{2009}2:30\u{202F}PM")
        #expect(en.text(Self.day, to: Self.day) == "Dec 27, 2026")
        #expect(en.text(Self.day, to: Self.day + 7, .dateTime.day().month()) == "Dec 27, 2026\u{2009}–\u{2009}Jan 3, 2027")
    }
    @Test func near() {
        let en = Locale("en"), now = Self.moment
        #expect(en.relative(-1, .day) == "yesterday" && en.relative(-1, .day, isNumeric: true) == "1 day ago" && en.relative(3, .week) == "in 3 weeks")
        #expect(Locale("de").relative(2, .day) == "übermorgen" && Locale("ru").relative(-5, .minute) == "5 минут назад")
        #expect(en.text(now.advanced(by: .seconds(-600)), relativeTo: now) == "10 minutes ago" && en.text(Moment(2027, 3, 1), relativeTo: now) == "in 3 months")
        #expect(en.text(.seconds(7500), width: .wide) == "2 hours, 5 minutes" && en.text(.seconds(0)) == "0 sec" && en.text(.seconds(3605)) == "1 hr")
    }
    @Test(.enabled(if: FileManager.default.fileExists(atPath: "/usr/share/zoneinfo"))) func zones() throws {
        for z in ["Europe/Berlin", "America/New_York", "Asia/Kolkata", "Australia/Sydney", "Europe/Dublin", "Africa/Casablanca", "UTC"] {
            let bytes = [UInt8](try Data(contentsOf: URL(fileURLWithPath: "/usr/share/zoneinfo/" + z))), f = Foundation.TimeZone(identifier: z)!, t = LocaleKit.TimeZone(file: bytes.span)!
            for s in stride(from: -2_000_000_000, to: 3_500_000_000, by: 12_345_678) { #expect(t.offset(at: s).seconds == f.secondsFromGMT(for: Date(timeIntervalSince1970: Double(s))), "\(z) \(s)") }
            let cut = LocaleKit.TimeZone(file: bytes.span.extracting(first: 60)) == nil
            #expect(cut)
        }
        let bytes = [UInt8](try Data(contentsOf: URL(fileURLWithPath: "/usr/share/zoneinfo/Europe/Berlin"))), berlin = LocaleKit.TimeZone(file: bytes.span)!
        // An hour that doesn't exist, and one that is there twice.
        #expect(berlin.moment(at: berlin.seconds(of: Moment(2026, 3, 29, 2, 30))) == Moment(2026, 3, 29, 3, 30))
        #expect(berlin.offset(at: Int(berlin.seconds(of: Moment(2026, 10, 25, 2, 30)))).isSummer)
        #expect(Locale("en").text(at: 1_800_000_000, in: berlin, .dateTime.hour().minute().timeZone()) == "9:00\u{202F}AM GMT+1")
    }
}

@Suite struct TextTests {
    @Test func lists() {
        #expect(Locale("en").text(["A"]) == "A" && Locale("en").text([]) == "" && Locale("en").text(["A", "B"]) == "A and B" && Locale("en").text(["A", "B", "C"]) == "A, B, and C")
        #expect(Locale("en-GB").text(["A", "B", "C"], .or) == "A, B or C")
        #expect(Locale("es").text(["Ana", "Isabel"]) == "Ana e Isabel" && Locale("es").text(["Ana", "hielo"]) == "Ana y hielo" && Locale("es").text(["siete", "ocho"], .or) == "siete u ocho")
        #expect(Locale("ja").text(["A", "B", "C"]) == "A、B、C")
    }
    @Test func languages() {
        #expect(["de", "ja", "ar", "zh-TW", "pt-BR"].map { Locale($0).name } == ["Deutsch", "日本語", "العربية", "繁體中文", "português"])
        #expect(Locale("de").name(of: Locale("fr")) == "Französisch")
        #expect(Locale("ar").isRightToLeft && Locale("az-Arab").isRightToLeft && !Locale("en").isRightToLeft)
        #expect(Locale("de").quoted("Ja") == "„Ja“")
        #expect(Locale("en-US").firstWeekday == 0 && Locale("de").firstWeekday == 1 && Locale("ar-EG").firstWeekday == 6 && Locale("he").isWeekend(5))
        #expect(Locale("de").currency == "EUR" && Locale("ja").currency == "JPY" && Locale("de-CH").currency == "CHF")
        #expect(Locale("xx").text(5) == "5" && Locale("").text(Day(2026, 1, 2)) != "")
    }
}
