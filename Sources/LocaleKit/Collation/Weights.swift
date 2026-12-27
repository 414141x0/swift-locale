// LocaleKit/Collation/Weights.swift
// What characters weigh, and how to walk through the weights of a text.

/// A weight: 32 bits for the letter, 16 for its accents and 16 for its form.
///
/// The first byte of the letter's part says how many bytes there are in all: common letters of Latin and digits have one, others three or
/// four. So the bytes of weights can be put one after the other and still be compared.
typealias Weight = UInt64

extension Weight {
    static let commonAccent: UInt64 = 200, commonForm: UInt64 = 2 << 9
    static let common = commonAccent << 16 | commonForm
    @inline(always) init(letter: UInt32, accent: UInt64 = commonAccent, form: UInt64 = commonForm) { self = UInt64(letter) &<< 32 | accent &<< 16 | form }
    @inline(always) var letter: UInt32 { UInt32(truncatingIfNeeded: self &>> 32) }
    @inline(always) var accent: UInt16 { UInt16(truncatingIfNeeded: self &>> 16) }
    @inline(always) var form: UInt16 { UInt16(truncatingIfNeeded: self) }
}

/// The order that all languages start from.
final class Root: Sendable {
    static let shared = Root()
    /// For each 64 characters: 0 and a block, 1 and the first of 64 weights that follow each other, or 2.
    let index = numbers(CollationData.blocks), weights = numbers(CollationData.weights), several = numbers(CollationData.several)
    let leads = numbers(CollationData.leads), narrow = numbers(CollationData.narrow)
    /// Marks with their classes, a bit for each block of 64 that has one, and characters that are made of others.
    let marks = numbers(CollationData.marks), composed = numbers(CollationData.composed), letters = numbers(CollationData.letters)
    private let han = numbers(CollationData.chinese)
    let marked: [UInt64]
    /// The groups that can change places, with the first bytes that they have.
    let groups: [(name: String, leads: ClosedRange<Int>)]

    private init() {
        var m = [UInt64](repeating: 0, count: 0x20000 >> 12)
        for i in stride(from: 0, to: marks.count, by: 2) { let b = Int(marks[i] >> 6); m[b >> 6] |= 1 << UInt64(b & 63) }
        marked = m
        groups = CollationData.groups.split(separator: " ").map { g in
            let p = g.split { $0 == ":" || $0 == "-" }
            return (String(p[0]), Int(p[1])!...Int(p[2])!)
        }
    }

    @inline(always) func value(_ c: UInt32) -> UInt32 {
        guard c < 0x30000 else { return c == 0xE0001 || c &- 0xE0020 < 96 || c &- 0xE0100 < 240 ? 1 : 0 }
        let b = Int(c &>> 6) &* 2, at = index[b &+ 1]
        return switch index[b] { case 0: weights[Int(at &* 64 &+ c & 63)]; case 1: at &+ (c & 63) &<< 5; default: 0 }
    }
    /// The class of a mark, or 0 for what isn't one.
    @inline(always) func mark(_ c: UInt32) -> UInt32 {
        if c < 0x300 || c >= 0x20000 || marked[Int(c &>> 12)] & 1 &<< UInt64(c &>> 6 & 63) == 0 { return 0 }
        return find(c, marks) ?? 0
    }
    /// Whether one beyond the first plane is a Chinese character.
    func isHan(_ c: UInt32) -> Bool { stride(from: 0, to: han.count, by: 2).contains { c >= han[$0] && c <= han[$0 + 1] } }
    /// The parts of a character, if it has any.
    func parts(_ c: UInt32) -> Range<Int>? {
        guard c >= 0xC0, let at = find(c, composed) else { return nil }
        return Int(at) + 1..<Int(at) + 1 + Int(letters[Int(at)])
    }
    private func find(_ c: UInt32, _ all: [UInt32]) -> UInt32? {
        var a = 0, b = all.count / 2
        while a < b { let m = (a &+ b) / 2; if all[m &* 2] < c { a = m &+ 1 } else { b = m } }
        return a < all.count / 2 && all[a &* 2] == c ? all[a &* 2 &+ 1] : nil
    }
}

/// The order of one language.
final class Order: Sendable {
    /// The weight of a character, and that of a mark that is part of it.
    /// If others can join it, then also which ones of ASCII.
    struct Quick { var first: Weight = 0, second: UInt32 = 0, isJoined = false, joins = SIMD2<UInt64>.zero }
    let root = Root.shared
    let tables: Tables
    /// The weights of the first 384 characters, or 0 where more has to be looked at.
    let latin: [Quick]
    /// Characters of ASCII after which a text can be taken apart, and first bytes of weights that belong to spaces and punctuation.
    let edges: SIMD2<UInt64>, punctuation: [Bool]
    let isUpperFirst: Bool, isBackwards: Bool

    init(_ name: String, first scripts: [String]) {
        let rules = CollationData.rules(name), root = root
        var u: [UInt32] = []
        if let r = rules { u = numbers(r.units) }
        let options = u.first ?? 0
        isUpperFirst = options & 1 != 0; isBackwards = options & 2 != 0
        let form: UInt64 = options & 1 != 0 ? 0xFFFF : 0xFFFE

        // The order of the scripts.
        let first = scripts.isEmpty ? (rules?.scripts ?? "").split(separator: " ").map { String($0) } : scripts
        let groups = root.groups
        var to = (0..<256).map { UInt32($0) }
        if !first.isEmpty {
            // Spaces, signs and digits stay in front if nobody says otherwise.
            var all = groups.indices.filter { groups[$0].name.hasPrefix("z") && !first.contains(groups[$0].name) }
            all += first.compactMap { f in groups.firstIndex { $0.name == f } }
            all += groups.indices.filter { !all.contains($0) }
            // What has no script of its own in the list goes with the letters before it.
            var next = UInt32(groups.map { $0.leads.lowerBound }.min() ?? 0)
            for g in all { for l in groups[g].leads { to[l] = next; next += 1 } }
            for l in Int(CollationData.old)..<Int(CollationData.han) { to[l] = next; next += 1 }
        }
        var pages = [UInt16](repeating: 0, count: 0x320), own = [UInt32](repeating: 0, count: 256), several: [UInt32] = [], weights: [Weight] = []
        func set(_ c: UInt32, _ v: UInt32) {
            let p = Int(c >> 8)
            if pages[p] == 0 { pages[p] = UInt16(own.count >> 8); own += repeatElement(0, count: 256) }
            own[Int(pages[p]) << 8 | Int(c & 255)] = v
        }
        if u.count > 5 {
            let n = Int(u[1]), m = Int(u[2]), k = Int(u[3]), h = Int(u[4]), a = 5 + n * 2, b = a + m, d = b + k * 5
            several = Array(u[a..<b])
            weights.reserveCapacity(k)
            for i in 0..<k {
                let r = u[(b + i * 5)..<(b + i * 5 + 5)], x = r.startIndex, p = r[x + 1]
                let letter: UInt32 = switch r[x] {
                case 0 where p == 0: 0
                case 0 where Self.isSingle(p >> 1, root) && p & 1 == 0: to[Int(Self.lead(p >> 1, root))] << 24
                // What comes behind a letter with one byte has the next first byte.
                case 0: to[Int(Self.lead(p >> 1, root)) + (Self.isSingle(p >> 1, root) ? 1 : 0)] << 24 | p << 8 | r[x + 2]
                case 1: to[Int(CollationData.han)] << 24 | (p + 1) << 8
                default: Self.implicit(p)
                }
                weights.append(Weight(letter: letter, accent: UInt64(r[x + 3]), form: UInt64(r[x + 4]) & form))
            }
            if options & 8 != 0 {
                var syllable: UInt32 = 0, i: UInt32 = 0
                for c in u[d..<(d + h)] {
                    if c >= 0xAC00, c < 0xD7A4 { syllable = c - 0xAC00; i = 0 } else { i += 1; set(c, 1 << 29 | syllable << 8 | min(i, 255)) }
                }
            } else { for i in 0..<h where u[d + i] != 0 { set(u[d + i], 1 << 30 | UInt32(i)) } }
            for i in 0..<n { set(u[5 + i * 2], u[6 + i * 2]) }
        }
        let t = Tables(root: root, pages: pages, own: own, several: several, weights: weights, leads: to, form: form)
        tables = t
        // What most texts are made of is looked up in one step.
        var latin = [Quick](repeating: Quick(), count: 384)
        for c in UInt32(0)..<384 {
            var out: [Weight] = [], v = t.value(c)
            if v & 1 << 28 == 0, v >> 18 == 6, c < 128 {
                // Others can join it. It is quick as long as none of them follows.
                let isOwn = t.isOwn(c), all = isOwn ? several : root.several, at = Int(v & 0x3FFFF)
                for i in 0..<Int(all[at + 1]) { let n = all[at + 2 + i * 2]; if n < 128 { latin[Int(c)].joins[n < 64 ? 0 : 1] |= 1 << UInt64(n & 63) } }
                v = all[at]; latin[Int(c)].isJoined = true
                t.add(v, isOwn, of: c, &out)
            } else if v >> 18 == 6 { continue } else { t.add(v, t.isOwn(c), of: c, &out) }
            if out.isEmpty { latin[Int(c)].first = Self.nothing; continue }
            if out.count == 1, out[0].letter != 0 { latin[Int(c)].first = out[0] }
            if out.count == 2, out[0].letter != 0, out[1].letter == 0 { latin[Int(c)] = Quick(first: out[0], second: UInt32(truncatingIfNeeded: out[1]), isJoined: latin[Int(c)].isJoined, joins: latin[Int(c)].joins) }
        }
        self.latin = latin

        var edges = ~SIMD2<UInt64>.zero
        func inner(_ c: UInt32, _ v: UInt32, _ all: [UInt32]) {
            guard v < 1 << 21, v >> 18 == 6 else { return }
            if c < 128 { edges[c < 64 ? 0 : 1] &= ~(1 << UInt64(c & 63)) }
            let at = Int(v & 0x3FFFF)
            for i in 0..<Int(all[at + 1]) { inner(all[at + 2 + i * 2], all[at + 3 + i * 2], all) }
        }
        for c in UInt32(0)..<128 { inner(c, t.value(c), t.isOwn(c) ? several : root.several) }
        self.edges = edges
        var p = [Bool](repeating: false, count: 256)
        for g in groups where g.name == "zspc" || g.name == "zpun" { for l in g.leads { p[Int(to[l])] = true } }
        punctuation = p
    }
    /// The next character, whatever it is.
    @inline(always) static func scalar(_ text: Span<UInt8>, _ at: inout Int) -> UInt32 {
        let b = UInt32(text[at]), n = text.count, i = at
        @inline(always) func more(_ k: Int) -> UInt32 { i &+ k < n ? UInt32(text[i &+ k] & 63) : 0 }
        if b < 0x80 { at &+= 1; return b }
        if b < 0xE0 { at = min(i &+ 2, n); return (b & 31) &<< 6 | more(1) }
        if b < 0xF0 { at = min(i &+ 3, n); return (b & 15) &<< 12 | more(1) &<< 6 | more(2) }
        at = min(i &+ 4, n)
        return (b & 7) &<< 18 | more(1) &<< 12 | more(2) &<< 6 | more(3)
    }
    /// The next character of Latin if it can be looked at alone, or nothing.
    @inline(always) static func latin(_ text: Span<UInt8>, _ at: inout Int, _ latin: Span<Quick>, isNumeric: Bool) -> Quick {
        let b = text[at]
        var c = UInt32(b), n = 1
        if b >= 0x80 {
            // Letters with accents take two bytes.
            guard b < 0xC6, at &+ 1 < text.count else { return Quick() }
            c = UInt32(b & 31) &<< 6 | UInt32(text[at &+ 1] & 63); n = 2
        }
        let q = latin[Int(c)]
        if q.first == 0 || isNumeric && c &- 48 < 10 { return Quick() }
        if q.isJoined || q.second != 0, at &+ n < text.count {
            let f = text[at &+ n]
            // Marks begin with CC, and what is joined can be beyond ASCII too.
            if f >= 0xCC || q.isJoined && (f >= 0x80 || q.joins[Int(f &>> 6)] & 1 &<< UInt64(f & 63) != 0) { return Quick() }
        }
        at &+= n
        return q
    }
    /// A weight that says that a character has none.
    static let nothing: Weight = 1 << 63 | 1 << 62 | 1 << 61 | 1

    static func lead(_ rank: UInt32, _ root: Root) -> UInt32 {
        let a = root.narrow[0]
        return rank >= a && rank <= root.narrow[1] ? root.narrow[Int(rank &- a) &+ 2] &>> 1 : root.leads[Int(rank &>> 5)]
    }
    /// Whether the first byte is all there is.
    static func isSingle(_ r: UInt32, _ root: Root) -> Bool { r >= root.narrow[0] && r <= root.narrow[1] && root.narrow[Int(r &- root.narrow[0]) &+ 2] & 1 != 0 }
    /// What a character without an entry weighs.
    static func implicit(_ c: UInt32) -> UInt32 {
        func old(_ c: UInt32, _ from: UInt32, _ to: UInt32) -> UInt32 { CollationData.old &<< 24 | (c &- from &+ to) &<< 8 }
        return switch c {
        case 0x4E00..<0xA000, 0xFA0E..<0xFA2A: CollationData.core &<< 24 | c &<< 8
        case 0x3400..<0x4DC0: (CollationData.core &+ 1) &<< 24 | c &<< 8
        case 0x20000..<0x34000 where Root.shared.isHan(c): (CollationData.core &+ c &>> 16) &<< 24 | (c & 0xFFFF) &<< 8
        case 0x1FFF00...: CollationData.last &<< 24 | (c & 0xFF) &<< 16
        // Scripts with as many characters as Chinese has: Tangut, Nushu, Khitan, Jurchen and seals.
        case 0x17000..<0x18800: old(c, 0x17000, 0x1)
        case 0x18D00..<0x18D80: old(c, 0x18D00, 0x1801)
        case 0x18800..<0x18B00: old(c, 0x18800, 0x1A00)
        case 0x18D80..<0x18E00: old(c, 0x18D80, 0x1E00)
        case 0x1B170..<0x1B300: old(c, 0x1B170, 0x2000)
        case 0x18B00..<0x18D00: old(c, 0x18B00, 0x2400)
        case 0x18E00..<0x19200: old(c, 0x18E00, 0x2800)
        case 0x3D000...0x3FC3F: old(c, 0x3D000, 0x4000)
        default: CollationData.open &<< 24 | c
        }
    }
}

/// Looks up what a character weighs, whatever it takes.
final class Tables: Sendable {
    let root: Root
    /// What the language changes: pages of 256 characters. 0 is nothing, and values have the form of those of the root, except for
    /// bit 30, a Chinese character with its place in the row of the language, and bit 29, one with the syllable that it is read as.
    let pages: [UInt16], own: [UInt32], several: [UInt32], weights: [Weight]
    /// Where the first byte of a weight goes, if the language has its scripts in another order.
    let leads: [UInt32]
    let form: UInt64

    init(root: Root, pages: [UInt16], own: [UInt32], several: [UInt32], weights: [Weight], leads: [UInt32], form: UInt64) {
        self.root = root; self.pages = pages; self.own = own; self.several = several; self.weights = weights; self.leads = leads; self.form = form
    }
    /// The weight of a character that has just one, or 0.
    @inline(always) func quick(_ c: UInt32) -> Weight {
        guard c < 0x32000 else { return 0 }
        let p = Int(pages[Int(c &>> 8)])
        if p != 0 {
            let o = own[p &<< 8 | Int(c & 255)]
            if o != 0 { return o &>> 30 == 1 ? Weight(letter: leads[Int(CollationData.han)] &<< 24 | (o & 0xFFFF &+ 1) &<< 8) : 0 }
        }
        let v = root.value(c)
        if v == 0 { return c &- 0x4E00 < 0x5200 ? Weight(letter: leads[Int(CollationData.core)] &<< 24 | c &<< 8) : 0 }
        if v == 1 || v >= 1 &<< 20 { return v &>> 18 == 4 ? mark(v) : 0 }
        let r = v &>> 5
        if r >= root.narrow[0], r <= root.narrow[1] { return Weight(letter: letter(r), form: shape(v & 31)) }
        return Weight(letter: leads[Int(root.leads[Int(r &>> 5)])] &<< 24 | r &<< 9, form: shape(v & 31))
    }
    private func letter(_ r: UInt32) -> UInt32 { leads[Int(Order.lead(r, root))] &<< 24 | (Order.isSingle(r, root) ? 0 : r &<< 9) }
    @inline(always) private func mark(_ v: UInt32) -> Weight {
        let i = UInt64(v &>> 5 & 0x1FFF)
        return Weight(letter: 0, accent: i == 0 ? Weight.commonAccent : 800 &+ i &* 200, form: shape(v & 31))
    }

    @inline(always) func changed(_ c: UInt32) -> UInt32 { c < 0x32000 ? own[Int(pages[Int(c &>> 8)]) &<< 8 | Int(c & 255)] : 0 }
    func isOwn(_ c: UInt32) -> Bool { changed(c) != 0 }
    @inline(always) func value(_ c: UInt32) -> UInt32 { let v = changed(c); return v != 0 ? v : root.value(c) }

    /// Puts the weights of a value behind others.
    func add(_ v: UInt32, _ isOwn: Bool, of c: UInt32, _ out: inout [Weight]) {
        if v < 1 << 20 {
            if v > 1 {
                out.append(Weight(letter: letter(v &>> 5), form: shape(v & 31)))
            } else if v == 0 { implicit(c, 2, &out) }
            return
        }
        if v >> 30 == 1 { out.append(Weight(letter: leads[Int(CollationData.han)] &<< 24 | (v & 0xFFFF &+ 1) &<< 8)); return }
        if v >> 29 == 1 {
            implicit(0xAC00 + v >> 8 & 0x3FFF, 2, &out)
            if let l = out.popLast() { out.append(Weight(letter: l.letter, accent: UInt64(l.accent) &+ UInt64(v & 255) &* 2)) }
            return
        }
        switch v >> 18 & 3 {
        case 0: out.append(mark(v))
        case 1:
            let all = isOwn ? several : root.several
            var i = Int(v & 0x3FFFF) &+ 1
            let end = i &+ Int(all[i &- 1])
            while i < end {
                let x = all[i]; i &+= 1
                if x &>> 18 == 7 {
                    if x & 1 != 0 { out.append(weights[Int(all[i])]); i &+= 1 } else { implicit(all[i], all[i &+ 1], &out); i &+= 2 }
                } else { add(x, isOwn, of: 0, &out) }
            }
        case 2: add((isOwn ? several : root.several)[Int(v & 0x3FFFF)], isOwn, of: c, &out)
        default: break
        }
    }
    private func shape(_ t: UInt32) -> UInt64 { (UInt64(t) &<< 9 | (0x65F00 &>> t & 1 != 0 || t == 0x1D ? 1 : 0)) & form }
    private func implicit(_ c: UInt32, _ t: UInt32, _ out: inout [Weight]) {
        if c >= 0xAC00, c < 0xD7A4 {
            let i = c &- 0xAC00, last = i % 28
            for x in [0x1100 &+ i / 588, 0x1161 &+ i % 588 / 28] { add(value(x), isOwn(x), of: x, &out) }
            if last > 0 { add(value(0x11A7 &+ last), false, of: 0x11A7 &+ last, &out) }
            return
        }
        let p = Order.implicit(c)
        out.append(Weight(letter: leads[Int(p &>> 24)] &<< 24 | p & 0xFFFFFF, form: shape(t)))
    }
}

/// Goes through the weights of a text.
struct Weights: ~Escapable {
    private let text: Span<UInt8>, latin: Span<Order.Quick>
    private let order: Order
    private var at = 0
    /// Weights that are ready, from the last to the first, and characters in parts that aren't looked up yet.
    private var ready: [Weight] = [], waiting: [UInt32] = [], isWaiting = false
    private var second: UInt32 = 0
    private let isNumeric: Bool

    /// - Parameter latin: Those of the order. A caller keeps them alive.
    @_lifetime(copy text, copy latin)
    init(_ text: Span<UInt8>, _ latin: Span<Order.Quick>, _ order: Order, isNumeric: Bool, from: Int = 0) {
        self.text = text; self.latin = latin; self.order = order; self.isNumeric = isNumeric; at = from
    }
    /// Where the text goes on after the weights that were given, if none are left over.
    var place: Int? { !isWaiting && second == 0 ? at : nil }

    var isEnd: Bool { @inline(always) get { at >= text.count } }
    /// The next weight, or 0 at the end.
    @_lifetime(self: copy self)
    @inline(always) mutating func next() -> Weight {
        if second != 0 { let s = second; second = 0; return Weight(s) }
        if isWaiting { return slow() }
        while at < text.count {
            let q = one()
            if q.first == 0 { return slow() }
            if q.first == Order.nothing { continue }
            second = q.second
            return q.first
        }
        return 0
    }
    /// The next character if it can be looked at alone. Otherwise the first weight is 0, and nothing has happened.
    @_lifetime(self: copy self)
    @inline(always) mutating func one() -> Order.Quick {
        let b = text[at]
        if b < 0xC6 { return Order.latin(text, &at, latin, isNumeric: isNumeric) }
        if isNumeric { return Order.Quick() }
        let from = at, c = scalar(), w = order.tables.quick(c)
        // Marks have an order among themselves.
        if w == 0 || at < text.count && text[at] >= 0xCC && order.root.mark(c) != 0 && isMarkNext() { at = from; return Order.Quick() }
        return Order.Quick(first: w)
    }
    private mutating func isMarkNext() -> Bool { peek().map { order.root.mark($0) != 0 } ?? false }

    @inline(always) private mutating func scalar() -> UInt32 { Order.scalar(text, &at) }
    /// The next character without going on.
    private mutating func peek() -> UInt32? {
        guard at < text.count else { return nil }
        let a = at, c = scalar(); at = a
        return c
    }
    /// Takes a character with all marks behind it, in parts and in their order.
    private mutating func take() -> Bool {
        guard at < text.count else { return false }
        let root = order.root
        repeat {
            let c = scalar()
            if let p = root.parts(c) { for i in p { put(root.letters[i]) } }
            else if c >= 0xAC00, c < 0xD7A4 { let i = c &- 0xAC00; put(0x1100 &+ i / 588); put(0x1161 &+ i % 588 / 28); if i % 28 > 0 { put(0x11A7 &+ i % 28) } }
            else { put(c) }
        } while peek().map { root.mark($0) > 0 } ?? false
        return true
    }
    private mutating func put(_ c: UInt32) {
        let k = order.root.mark(c)
        var i = waiting.count
        if k > 0 { while i > 0 { let o = order.root.mark(waiting[i &- 1]); if o <= k { break }; i &-= 1 } }
        waiting.insert(c, at: i)
    }

    @_lifetime(self: copy self)
    @inline(never) private mutating func slow() -> Weight {
        while true {
            if let w = ready.popLast() { isWaiting = !ready.isEmpty || !waiting.isEmpty; return w }
            let t = order.tables
            if waiting.isEmpty {
                guard let c = peek() else { isWaiting = false; return 0 }
                if isNumeric, let n = digits() { ready = n; continue }
                let v = t.value(c), a = at
                _ = scalar()
                // Most characters stand for themselves.
                if v &>> 18 != 6 || v >= 1 << 21, order.root.mark(c) == 0, peek().map({ $0 < 0x300 || order.root.mark($0) == 0 }) ?? true {
                    t.add(v, t.isOwn(c), of: c, &ready); ready.reverse()
                    continue
                }
                at = a
                _ = take()
            }
            // The longest text that has weights of its own.
            let c = waiting.removeFirst(), isOwn = t.isOwn(c)
            var v = t.value(c)
            if v < 1 << 21, v &>> 18 == 6 {
                let all = isOwn ? t.several : order.root.several
                func join(_ n: UInt32, _ c: UInt32) -> UInt32? {
                    guard n < 1 << 21, n &>> 18 == 6 else { return nil }
                    var a = Int(n & 0x3FFFF), b = Int(all[a &+ 1])
                    let from = a &+ 2; a = 0
                    while a < b { let m = (a &+ b) / 2; if all[from &+ m &* 2] < c { a = m &+ 1 } else { b = m } }
                    return a < Int(all[from &- 1]) && all[from &+ a &* 2] == c ? all[from &+ a &* 2 &+ 1] : nil
                }
                func isWhole(_ v: UInt32) -> Bool { v &>> 18 != 6 || all[Int(v & 0x3FFFF)] != 0 }
                var n = v, i = 0, used = 0
                while true {
                    if i == waiting.count, !take() { break }
                    guard let m = join(n, waiting[i]) else { break }
                    n = m; i &+= 1
                    if isWhole(m) { v = m; used = i }
                }
                waiting.removeFirst(used)
                // Marks that belong to it though others are between them.
                i = 0
                var last: UInt32 = 0
                while i < waiting.count {
                    let k = order.root.mark(waiting[i])
                    if k == 0 { break }
                    if k > last || i == 0, let m = join(v, waiting[i]), isWhole(m) { v = m; waiting.remove(at: i) } else { last = k; i &+= 1 }
                }
            }
            t.add(v, isOwn, of: c, &ready); ready.reverse()
        }
    }

    /// Numbers by what they are worth: first how many digits they have, then the digits. Neither is ever 0, which would be a shorter key.
    private mutating func digits() -> [Weight]? {
        func digit(_ c: UInt32) -> UInt32? {
            if c &- 48 < 10 { return c &- 48 }
            guard c >= 0x660 else { return nil }
            // Digits of other scripts weigh the same as those of ASCII.
            var w: [Weight] = []
            let t = order.tables, v = t.value(c)
            guard v < 1 << 20, v > 1 else { return nil }
            t.add(v, false, of: c, &w)
            let first = order.tables.leads[Int(CollationData.digits)], l = w[0].letter
            return l & 0xFFFFFF == 0 && l &>> 24 >= first && l &>> 24 <= first &+ 18 ? (l &>> 24 &- first) / 2 : nil
        }
        var all: [UInt32] = []
        let start = at
        while let c = peek(), let d = digit(c) { _ = scalar(); if d > 0 || !all.isEmpty { all.append(d) } }
        if at == start { return nil }
        let lead = order.tables.leads[Int(CollationData.digits)] &- 1
        var out = [Weight(letter: lead &<< 24 | UInt32(min(all.count, 0xFFFE) &+ 1) &<< 8)]
        for i in stride(from: 0, to: all.count, by: 4) {
            var n: UInt32 = 0
            for j in i..<i + 4 { n = n &* 10 &+ (j < all.count ? all[j] : 0) }
            out.append(Weight(letter: lead &<< 24 | (n &+ 1) &<< 8))
        }
        out.reverse()
        return out
    }
}
