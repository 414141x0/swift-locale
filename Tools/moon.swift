import Foundation
// Facts about calendars that follow the moon: when years begin and how long their months are.
let utc = TimeZone(identifier: "UTC")!
var g = Foundation.Calendar(identifier: .gregorian); g.timeZone = utc
func table(_ id: Foundation.Calendar.Identifier, _ zone: String) -> [Int] {
    var c = Foundation.Calendar(identifier: id); c.timeZone = utc
    var out: [Int] = []
    for y in 1899...2101 {
        // The first day of the year that begins in y.
        var d = g.date(from: DateComponents(year: y, month: 1, day: 15))!
        while true { let x = c.dateComponents([.month, .day, .isLeapMonth], from: d); if x.month == 1, x.day == 1, x.isLeapMonth != true { break }; d += 86400 }
        let start = Int(d.timeIntervalSince(g.date(from: DateComponents(year: y, month: 1, day: 1))!) / 86400)
        var lengths = 0, leap = 0, i = 0, n = 0
        while true {
            d += 86400; n += 1
            let x = c.dateComponents([.month, .day, .isLeapMonth], from: d)
            if x.day == 1 {
                if n == 30 { lengths |= 1 << i }
                i += 1; n = 0
                if x.isLeapMonth == true { leap = i }
                if x.month == 1, x.isLeapMonth != true || i > 13 { break }
            }
        }
        out += [start << 4 | leap, lengths]
    }
    return out
}
print("chinese", table(.chinese, "").map(String.init).joined(separator: " "))
print("dangi", table(.dangi, "").map(String.init).joined(separator: " "))
var u = Foundation.Calendar(identifier: .islamicUmmAlQura); u.timeZone = utc
var out: [Int] = []
for y in 1300...1600 { var b = 0; for m in 1...12 { let d = u.date(from: DateComponents(year: y, month: m, day: 1))!; if u.range(of: .day, in: .month, for: d)!.count == 30 { b |= 1 << (m - 1) } }; out.append(b) }
print("umalqura", out.map(String.init).joined(separator: " "))
print("start", u.date(from: DateComponents(year: 1300, month: 1, day: 1))!.timeIntervalSince1970 / 86400)
