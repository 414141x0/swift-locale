// LocaleKit/Units.swift
// Tables that are kept as texts, see Tools/pack.py.

/// Numbers of 21 bits, three bytes each.
func numbers(_ text: String, from: Int = 0, count: Int? = nil) -> [UInt32] {
    let u = text.utf8, s = u.span, n = count ?? s.count / 3 - from
    return [UInt32](capacity: n) { out in
        for i in 0..<n {
            let at = (from &+ i) &* 3
            out.append(UInt32(s[at]) | UInt32(s[at &+ 1]) &<< 7 | UInt32(s[at &+ 2]) &<< 14)
        }
    }
}
