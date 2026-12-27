// LocaleKit/Collation/Collator.swift
// Texts in the order of a language.

/// Compares texts the way people who speak a language expect it: in German ä stands next to a, in Swedish at the end.
///
///     names.sorted(in: Locale("sv"))
///     let files = Collator(locale, isNumeric: true)
///     people.sort { files.isLess($0.name, $1.name) }
///
/// It follows the Unicode Collation Algorithm with the orders of Unicode's CLDR for more than a hundred languages. A collator is made in
/// some microseconds and shared freely.
public struct Collator: Sendable {
    /// How small a difference may be to count.
    public enum Strength: UInt8, Sendable, Comparable {
        /// Only letters: a, á and A are the same.
        case primary
        /// Accents too: a and á differ, a and A don't.
        case secondary
        /// And whether letters are large, small, wide or raised.
        case tertiary
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }
    /// Which order a language uses, if it has several.
    public struct Kind: Sendable, Hashable {
        let name: String
        /// The usual one.
        public static let standard = Kind(name: "")
        /// For finding instead of ordering: more counts as the same.
        public static let search = Kind(name: "search")
        /// German names: ä is like ae.
        public static let phonebook = Kind(name: "phonebook")
        /// Such as ch as a letter in Spanish.
        public static let traditional = Kind(name: "traditional")
        /// Chinese by how many strokes a character has. It is the usual one for traditional characters.
        public static let stroke = Kind(name: "stroke")
        /// Chinese by its sounds in Zhuyin.
        public static let zhuyin = Kind(name: "zhuyin")
        /// As in dictionaries, for Sinhala.
        public static let dictionary = Kind(name: "dictionary")
        /// By sounds, for Lingala.
        public static let phonetic = Kind(name: "phonetic")
        /// European ordering rules, for texts in several languages.
        public static let european = Kind(name: "eor")
    }

    let order: Order
    public var strength: Strength
    /// Whether numbers count by what they are worth, so that "file 9" comes before "file 10".
    public var isNumeric: Bool
    /// Whether spaces and punctuation don't count.
    public var ignoresPunctuation: Bool

    /// - Parameter first: Scripts that come before all others, such as `["Cyrl"]`, if not those that the language has in front.
    public init(_ locale: Locale = Locale(), kind: Kind = .standard, strength: Strength = .tertiary, isNumeric: Bool = false, ignoresPunctuation: Bool = false, first: [String] = []) {
        order = Order(Self.name(locale, kind), first: first)
        self.strength = strength; self.isNumeric = isNumeric; self.ignoresPunctuation = ignoresPunctuation
    }
    private static func name(_ l: Locale, _ kind: Kind) -> String {
        for n in l.chain {
            let own = kind.name.isEmpty && n == "zh-Hant" ? "stroke" : kind.name
            for m in own.isEmpty ? [n] : [n + "/" + own, own == "stroke" || own == "zhuyin" ? "zh/" + own : ""] where !m.isEmpty && CollationData.rules(m) != nil { return m }
        }
        return kind.name.isEmpty ? "" : CollationData.rules("und/" + kind.name) != nil ? "und/" + kind.name : name(l, .standard)
    }

    // MARK: Two texts

    /// Less than 0 if `a` comes first, 0 if there is no difference that counts, and more than 0 if `b` comes first.
    public func compare(_ a: String, _ b: String) -> Int {
        let x = a.utf8Span, y = b.utf8Span
        return compare(x.span, y.span)
    }
    public func isLess(_ a: String, _ b: String) -> Bool { compare(a, b) < 0 }
    public func isSame(_ a: String, _ b: String) -> Bool { compare(a, b) == 0 }

    /// The same for texts in UTF-8.
    public func compare(_ a: Span<UInt8>, _ b: Span<UInt8>) -> Int {
        let n = min(a.count, b.count)
        var i = 0
        while i < n, a[i] == b[i] { i &+= 1 }
        if i == a.count, i == b.count { return 0 }
        // What is the same in both doesn't count, but what follows can still belong to it.
        while i > 0 {
            let p = a[i &- 1], x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if p < 128, x < 0xCC, y < 0xCC, order.edges[Int(p &>> 6)] & 1 &<< UInt64(p & 63) != 0, !isNumeric || p &- 48 > 9 { break }
            i &-= 1
        }
        // Most texts differ in a letter that can be looked at alone.
        if !ignoresPunctuation {
            let latin = order.latin, tables = order.tables
            var x = i, y = i
            while x < a.count, y < b.count {
                let p: Weight, q: Weight
                if a[x] < 0xC6, b[y] < 0xC6 {
                    p = Order.latin(a, &x, latin.span, isNumeric: isNumeric).first; q = Order.latin(b, &y, latin.span, isNumeric: isNumeric).first
                } else {
                    if isNumeric { break }
                    let c = Order.scalar(a, &x), d = Order.scalar(b, &y)
                    // Syllables of Hangul are in order, unless only one of them has a consonant at the end.
                    if c &- 0xAC00 < 11172, d &- 0xAC00 < 11172, tables.pages[0xAC] == 0, x >= a.count || a[x] < 0xCC || a[x] > 0xE0, y >= b.count || b[y] < 0xCC || b[y] > 0xE0 {
                        let u = (c &- 0xAC00) / 28, v = (d &- 0xAC00) / 28, s = (c &- 0xAC00) % 28, t = (d &- 0xAC00) % 28
                        if u != v { return u < v ? -1 : 1 }
                        if s != t { if s == 0 || t == 0 { break }; return s < t ? -1 : 1 }
                        continue
                    }
                    p = tables.quick(c); q = tables.quick(d)
                    // A mark could belong to the letter.
                    if x < a.count && a[x] >= 0xCC && order.root.mark(c) != 0 || y < b.count && b[y] >= 0xCC && order.root.mark(d) != 0 { break }
                }
                if p == 0 || q == 0 || p == Order.nothing || q == Order.nothing { break }
                if p.letter != q.letter { if p.letter == 0 || q.letter == 0 { break }; return p.letter < q.letter ? -1 : 1 }
            }
        }
        return compare(a, b, from: i)
    }
    private func compare(_ a: Span<UInt8>, _ b: Span<UInt8>, from: Int) -> Int {
        let latin = order.latin
        var x = Weights(a, latin.span, order, isNumeric: isNumeric, from: from), y = Weights(b, latin.span, order, isNumeric: isNumeric, from: from)
        if ignoresPunctuation { return slow(&x, &y, a, b, from) }
        // As long as every character stands for itself, both go side by side, and one walk is enough.
        var accents = 0, forms = 0
        if !order.isBackwards {
            while true {
                let isEnd = x.isEnd, isOtherEnd = y.isEnd
                if isEnd || isOtherEnd {
                    if !isEnd || !isOtherEnd { break }
                    return strength > .primary && accents != 0 ? accents : strength > .secondary ? forms : 0
                }
                let p = x.one(), q = y.one()
                if p.first == 0 || q.first == 0 || p.first == Order.nothing || q.first == Order.nothing || p.first.letter == 0 || q.first.letter == 0 { break }
                if p.first.letter != q.first.letter { return p.first.letter < q.first.letter ? -1 : 1 }
                if accents == 0, p.first.accent != q.first.accent || p.second != q.second {
                    accents = p.first.accent != q.first.accent ? (p.first.accent < q.first.accent ? -1 : 1) : (p.second >> 16 == q.second >> 16 ? 0 : p.second < q.second ? -1 : 1)
                }
                if forms == 0 {
                    let u = form(p.first), v = form(q.first)
                    if u != v { forms = u < v ? -1 : 1 } else if p.second != q.second { forms = p.second < q.second ? -1 : 1 }
                }
            }
            x = Weights(a, latin.span, order, isNumeric: isNumeric, from: from); y = Weights(b, latin.span, order, isNumeric: isNumeric, from: from)
        }
        while true {
            var p = x.next(), q = y.next()
            while p != 0, p.letter == 0 { p = x.next() }
            while q != 0, q.letter == 0 { q = y.next() }
            if p.letter != q.letter { return p.letter < q.letter ? -1 : 1 }
            if p == 0 { break }
        }
        if strength == .primary { return 0 }
        x = Weights(a, latin.span, order, isNumeric: isNumeric, from: from); y = Weights(b, latin.span, order, isNumeric: isNumeric, from: from)
        if order.isBackwards {
            let d = Self.backwards(&x, &y)
            if d != 0 { return d }
        } else {
            while true {
                var p = x.next(), q = y.next()
                while p != 0, p.accent == 0 { p = x.next() }
                while q != 0, q.accent == 0 { q = y.next() }
                if p.accent != q.accent { return p.accent < q.accent ? -1 : 1 }
                if p == 0 { break }
            }
        }
        if strength == .secondary { return 0 }
        x = Weights(a, latin.span, order, isNumeric: isNumeric, from: from); y = Weights(b, latin.span, order, isNumeric: isNumeric, from: from)
        while true {
            let p = x.next(), q = y.next()
            if form(p) != form(q) { return form(p) < form(q) ? -1 : 1 }
            if p == 0 { return 0 }
        }
    }
    /// Where capital letters come first, all others go behind them.
    @inline(always) private func form(_ w: Weight) -> UInt16 { order.isUpperFirst && w != 0 && w & 1 == 0 ? w.form | 0x8000 : w.form }
    private static func backwards(_ x: inout Weights, _ y: inout Weights) -> Int {
        func all(_ w: inout Weights) -> [UInt16] {
            var a: [UInt16] = []
            while true { let w = w.next(); if w == 0 { return a.reversed() }; if w.accent != 0 { a.append(w.accent) } }
        }
        let a = all(&x), b = all(&y)
        for (p, q) in zip(a, b) where p != q { return p < q ? -1 : 1 }
        return a.count - b.count
    }
    private func slow(_ x: inout Weights, _ y: inout Weights, _ a: Span<UInt8>, _ b: Span<UInt8>, _ from: Int) -> Int {
        let p = weights(&x), q = weights(&y)
        func first(_ part: (Weight) -> UInt32, _ isReversed: Bool = false) -> Int {
            var u = p.map(part).filter { $0 != 0 }, v = q.map(part).filter { $0 != 0 }
            if isReversed { u.reverse(); v.reverse() }
            for (i, j) in zip(u, v) where i != j { return i < j ? -1 : 1 }
            return u.count - v.count
        }
        var d = first { $0.letter }
        if d == 0, strength > .primary { d = first({ UInt32($0.accent) }, order.isBackwards) }
        if d == 0, strength > .secondary { d = first { UInt32(form($0)) } }
        return d
    }
    /// All weights that count.
    func weights(_ x: inout Weights) -> [Weight] {
        var all: [Weight] = [], isLeftOut = false
        while true {
            let w = x.next()
            if w == 0 { return all }
            if ignoresPunctuation {
                // Marks go with what they are on.
                if w.letter != 0 { isLeftOut = order.punctuation[Int(w.letter >> 24)] }
                if isLeftOut { continue }
            }
            all.append(w)
        }
    }

    // MARK: Many texts

    /// What a text weighs, to compare it many times or to keep it.
    public func key(for text: String) -> CollationKey {
        let u = text.utf8Span, latin = order.latin
        var w = Weights(u.span, latin.span, order, isNumeric: isNumeric)
        let all = weights(&w)
        return CollationKey(bytes: [UInt8](capacity: all.count * 10 + 2) { out in
            for w in all where w.letter != 0 {
                let l = Self.bytes(w.letter)
                for i in 0..<l { out.append(UInt8(truncatingIfNeeded: w.letter &>> UInt32(24 &- i &* 8))) }
            }
            /// One byte for what is common, so that keys stay short.
            func put(_ v: UInt16, _ common: UInt16) {
                if v == common { out.append(3); return }
                if v < common { out.append(2); out.append(UInt8(truncatingIfNeeded: v &>> 8)) } else { out.append(UInt8(truncatingIfNeeded: v &>> 8 &+ 4)) }
                out.append(UInt8(truncatingIfNeeded: v))
            }
            if strength == .primary { return }
            out.append(1)
            let accent = UInt16(Weight.commonAccent), common = UInt16(Weight.commonForm) | (order.isUpperFirst ? 0x8000 : 0)
            if order.isBackwards { for w in all.reversed() where w.accent != 0 { put(w.accent, accent) } } else { for w in all where w.accent != 0 { put(w.accent, accent) } }
            if strength == .secondary { return }
            out.append(1)
            for w in all { put(form(w), common) }
        })
    }
    /// How many bytes a letter needs: one for the common ones, four for those that a language has put between others.
    @inline(always) private static func bytes(_ l: UInt32) -> Int {
        if l & 0xFFFFFF == 0 { return 1 }
        return l & 0xFF != 0 || l &>> 24 >= CollationData.open ? 4 : 3
    }

    private struct Entry {
        let start: UInt128, index: Int
        init(start: UInt128, index: Int) { self.start = start; self.index = index }
    }
    /// The first sixteen bytes of the letters, enough to tell most texts apart.
    private func start(_ text: Span<UInt8>) -> UInt128 {
        let latin = order.latin
        var w = Weights(text, latin.span, order, isNumeric: isNumeric), out: UInt128 = 0, room = 128, isLeftOut = false
        while room > 0 {
            let x = w.next()
            if x == 0 { break }
            if x.letter == 0 { continue }
            if ignoresPunctuation { isLeftOut = order.punctuation[Int(x.letter >> 24)]; if isLeftOut { continue } }
            let n = Self.bytes(x.letter) &* 8
            room &-= n
            out |= room >= 0 ? UInt128(x.letter &>> UInt32(32 &- n)) &<< UInt128(room) : UInt128(x.letter &>> UInt32(32 &- n &- room))
        }
        return out
    }
    /// Elements in the order of their texts. Those that are the same stay in the order that they had.
    public func sorted<S: Sequence>(_ all: S, by text: (S.Element) -> String) -> [S.Element] {
        let all = Array(all), texts = all.map(text)
        var entries = [Entry](capacity: texts.count) { out in
            for i in texts.indices { let u = texts[i].utf8Span; out.append(Entry(start: start(u.span), index: i)) }
        }
        entries.sort { a, b in
            if a.start != b.start { return a.start < b.start }
            let d = compare(texts[a.index], texts[b.index])
            return d == 0 ? a.index < b.index : d < 0
        }
        return entries.map { all[$0.index] }
    }
    public func sorted(_ all: some Sequence<String>) -> [String] { sorted(all) { $0 } }
}

/// A text turned into bytes that are in the order of a language. Compare only keys of the same ``Collator``.
public struct CollationKey: Comparable, Hashable, Sendable {
    public let bytes: [UInt8]
    public static func < (a: Self, b: Self) -> Bool {
        let x = a.bytes.span, y = b.bytes.span
        for i in 0..<min(x.count, y.count) where x[i] != y[i] { return x[i] < y[i] }
        return x.count < y.count
    }
}

extension Sequence<String> {
    /// In the order of a language, with numbers by what they are worth.
    public func sorted(in locale: Locale) -> [String] { Collator(locale, isNumeric: true).sorted(self) }
}
