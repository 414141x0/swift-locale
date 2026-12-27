// LocaleKit/Collation/Sections.swift

/// The letters beside a long list, and under which of them a text belongs.
///
///     let sections = Sections(locale)
///     sections.titles                      // A, B, C … Z, #
///     sections[of: "Émile"]                // 4, which is E
///
/// Chinese texts stand under the letter of their Pinyin, or under how many strokes they have. What belongs to no letter stands under "#".
public struct Sections: Sendable {
    public let titles: [String]
    private let collator: Collator
    /// Where a section begins, with the number of its title. A title can have two: one for Latin and one for Chinese.
    private let starts: [(text: String, group: Int, title: Int)]

    /// - Parameter collator: The order of the list, if it isn't the usual one.
    public init(_ locale: Locale, collator: Collator? = nil) {
        let c = collator ?? Collator(locale)
        var primary = c
        primary.strength = .primary; primary.isNumeric = false
        // The orders of Chinese say where a sound or a number of strokes begins, behind a character that is nothing else.
        let chinese = primary.group(of: "一")
        func mark(_ s: String) -> String { String(Unicode.Scalar(0xFDD0 as UInt32).map { Character($0) } ?? " ") + s }
        func strokes(_ n: Int) -> String { mark(String(Unicode.Scalar(0x2800 + UInt32(n)).map { Character($0) } ?? " ")) }
        var names: [String] = [], all: [(text: String, group: Int, title: Int)] = []
        if primary.group(of: strokes(1)) == chinese {
            for n in 1..<64 where primary.group(of: strokes(n)) == chinese { all.append((strokes(n), chinese, names.count)); names.append("\(n)劃") }
        } else {
            let letters = (locale.texts[LocaleData.At.index] ?? "A B C D E F G H I J K L M N O P Q R S T U V W X Y Z").split(separator: " ").map { String($0) }
            for n in primary.sorted(letters) where names.isEmpty || !primary.isSame(names[names.count - 1], n) {
                all.append((n, primary.group(of: n), names.count))
                if primary.group(of: mark(n)) == chinese, chinese != all[all.count - 1].group { all.append((mark(n), chinese, names.count)) }
                names.append(n)
            }
        }
        titles = names + ["#"]; starts = all; self.collator = primary
    }
    /// The number of the title that a text belongs to.
    public subscript(of text: String) -> Int {
        let g = collator.group(of: text)
        var best: (text: String, group: Int, title: Int)?
        for s in starts where s.group == g && collator.compare(s.text, text) <= 0 { if let b = best, collator.compare(b.text, s.text) > 0 { continue }; best = s }
        return best?.title ?? titles.count - 1
    }
}

extension Collator {
    /// Which script the first letter of a text belongs to, or less than 0.
    func group(of text: String) -> Int {
        let u = text.utf8Span, latin = order.latin
        var w = Weights(u.span, latin.span, order, isNumeric: false)
        while true {
            let x = w.next()
            if x == 0 { return -1 }
            if x.letter == 0 { continue }
            let lead = x.letter >> 24
            return order.root.groups.firstIndex { $0.leads.contains { order.tables.leads[$0] == lead } } ?? -1
        }
    }

    /// Where a text contains another one, by the rules of the language.
    ///
    ///     Collator(locale, kind: .search, strength: .primary).range(of: "strasse", in: "Hauptstraße 5")
    ///
    /// A place begins and ends between characters, never between a letter and its accent.
    public func range(of wanted: String, in text: String) -> Range<String.Index>? {
        let w = units(wanted)
        if w.isEmpty { return text.startIndex..<text.startIndex }
        var places: [String.Index] = [], all: [[UInt64]] = []
        // Each character alone. What belongs together in the language is tried as one below.
        for i in text.indices { places.append(i); all.append(units(String(text[i]))) }
        places.append(text.endIndex)
        for from in all.indices where !all[from].isEmpty {
            var at = 0, i = from
            while i < all.count, at < w.count {
                let c = all[i]
                if at + c.count <= w.count, (0..<c.count).allSatisfy({ c[$0] == w[at + $0] }) { at += c.count; i += 1; continue }
                break
            }
            if at == w.count {
                // Marks that follow without a letter belong to it.
                while i < all.count, all[i].isEmpty, i > from, strength == .primary, text[places[i]].unicodeScalars.allSatisfy({ order.root.mark($0.value) != 0 }) { i += 1 }
                return places[from]..<places[i]
            }
            // Letters such as ch in Slovak weigh something else together.
            if i < all.count, i + 1 < all.count, i - from < wanted.count + 2 {
                let end = min(from + wanted.count, all.count)
                if units(String(text[places[from]..<places[end]])) == w { return places[from]..<places[end] }
            }
        }
        return nil
    }
    /// Whether a text contains another one, by the rules of the language.
    public func contains(_ wanted: String, in text: String) -> Bool { range(of: wanted, in: text) != nil }
    /// Weights with only what counts.
    private func units(_ text: String) -> [UInt64] {
        let u = text.utf8Span, latin = order.latin
        var w = Weights(u.span, latin.span, order, isNumeric: isNumeric)
        return weights(&w).compactMap { x in
            if strength == .primary { return x.letter == 0 ? nil : UInt64(x.letter) }
            return strength == .secondary ? UInt64(x.letter) << 16 | UInt64(x.accent) : x
        }
    }
}
