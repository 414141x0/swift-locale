// LocaleKit/Texts.swift
// What Unicode's CLDR knows about a language.

import Synchronization

/// The texts of one language, with those that it has from its parents.
final class Texts: Sendable {
    private let sources: [String]
    /// For each text: from which source it is, where it begins and how long it is.
    private let places: [UInt32]

    /// - Parameter name: Of a language that there is data for.
    init(_ name: String) {
        var chain = [name]
        while let p = Self.parent(chain[chain.count - 1]) { chain.append(p) }
        let sources = chain.reversed().compactMap { LocaleData.texts($0) }
        var places = [UInt32](repeating: 0, count: Int(LocaleData.count))
        for (k, s) in sources.enumerated() {
            let u = s.utf8, b = u.span
            var at = 0, i = 0
            func number() -> Int { Int(b[at &+ 1]) | Int(b[at &+ 2]) &<< 7 }
            while at < b.count {
                switch b[at] {
                case 2: i += number(); at += 3
                case 3: places[i] = places[number()]; i += 1; at += 3
                default:
                    let from = at
                    while b[at] != 1 { at &+= 1 }
                    places[i] = UInt32(k) << 29 | UInt32(from) << 12 | UInt32(at - from); i += 1; at += 1
                }
            }
        }
        self.sources = sources; self.places = places
    }
    static func parent(_ n: String) -> String? {
        if n == "und" { return nil }
        if let p = find(n, in: LocaleData.parents) { return p }
        var parts = n.split(separator: "-")
        parts.removeLast()
        return parts.isEmpty ? "und" : parts.joined(separator: "-")
    }
    subscript(_ i: Int) -> String? {
        let p = places[i]
        if p == 0 { return nil }
        let u = sources[Int(p >> 29)].utf8, from = u.index(u.startIndex, offsetBy: Int(p >> 12 & 0x1FFFF))
        return String(u[from..<u.index(from, offsetBy: Int(p & 0xFFF))])
    }
    /// The form for a number of things.
    func form(_ i: Int, _ p: Locale.Plural) -> String? { self[i + Int(p.rawValue)] ?? self[i + 5] }
}

/// The second word of the entry that begins with a word.
func find(_ word: String, in list: String) -> String? {
    let w = word.utf8.span, u = list.utf8, l = u.span
    var i = 0
    while i < l.count {
        var k = 0
        while k < w.count, i + k < l.count, l[i &+ k] == w[k] { k += 1 }
        let isIt = k == w.count && i + k < l.count && l[i + k] == 32
        let from = i + k + 1
        while i < l.count, l[i] != 59 { i += 1 }
        if isIt { return String(u[u.index(u.startIndex, offsetBy: from)..<u.index(u.startIndex, offsetBy: i)]) }
        i += 1
    }
    return nil
}

/// The number of a word in a list with blanks between.
func place(_ word: String, in list: String) -> Int? {
    let w = word.utf8.span, u = list.utf8, l = u.span
    var i = 0, n = 0
    while i < l.count {
        var k = 0
        while k < w.count, i + k < l.count, l[i &+ k] == w[k] { k += 1 }
        if k == w.count, i + k == l.count || l[i + k] == 32 { return n }
        while i < l.count, l[i] != 32 { i += 1 }
        i += 1; n += 1
    }
    return nil
}

/// Works out facts when somebody asks for them, once for all copies of a ``Locale``.
final class Shelf: Sendable {
    private let known = AtomicLazyReference<Facts>(), language: String
    init(_ language: String) { self.language = language }
    var facts: Facts { known.load() ?? known.storeIfNil(Facts(language)) }
}
