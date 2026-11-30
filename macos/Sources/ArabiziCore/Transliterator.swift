import Foundation

public struct TranslitRule: Sendable {
    public enum Anchor: Sendable {
        case any
        case start
        case end
    }

    public let latin: [UInt8]
    public let arabic: [Character]
    public let arabicString: String
    public let cost: Double
    public let anchor: Anchor

    public init(latin: String, arabic: String, cost: Double, anchor: Anchor = .any) {
        self.latin = Array(latin.utf8)
        let ar = arabic == "-" ? "" : arabic
        self.arabicString = ar
        self.arabic = Array(ar)
        self.cost = cost
        self.anchor = anchor
    }
}

public final class Transliterator: @unchecked Sendable {
    private final class TrieNode {
        var children: [Character: TrieNode] = [:]
        var freq: Double = 0
    }

    public static let defaultRulesSpec: String = """
    b ب 0|p ب .5|v ف .5|f ف 0|m م 0|n ن 0|l ل 0|r ر 0|w و 0|y ي 0|j ج 0|q ق 0|x كس 1
    t ت 0|t ط 1|t ة 1.2 $|th ث 0|th ذ 1|th ته 1.5|d د 0|d ض 1|dh ذ 0|dh ض .5|dh ظ 1
    s س 0|s ص 1|s ث 1.6|sh ش 0|ch ش .5|z ز 0|z ظ 1|z ذ 1.2|k ك 0|k ق 1.2|kh خ 0
    g ج .3|g ق .5|g غ 1|gh غ 0|h ه 0|h ح .6|h ة .8 $|c ك .5|c س 1|ck ك 0
    2 ء 0|2 أ 0|2 إ .3|2 ئ .4|2 ؤ .5|2 آ .5|3 ع 0|3' غ 0|5 خ 0|6 ط 0|6' ظ 0
    7 ح 0|7' خ 0|8 ق 0|8 غ .5|9 ص 0|9' ض 0|9 ق 1
    a - .3|a ا .3|a ع 1.6|a ة .4 $|a ى .6 $|an اً 0 $|an ان .3 $|a ا .2 ^|a أ 0 ^|a إ 1 ^|a ع 1 ^|a آ 1 ^
    aa ا 0|aa آ .3 ^|aa عا 1|ah ة .2 $|ah اه .8 $|eh ة .3 $|e ة .6 $|e ي .6 $
    e - .1|e ي .8|e ا 1|e إ .3 ^|e ا .5 ^|e أ .6 ^|e ع 1.6
    i - .2|i ي .3|i إ .2 ^|i ا .5 ^|i ع 1.6|ee ي 0|ii ي 0|ie ي .3
    o - .3|o و .3|o أ .4 ^|o ا .7 ^|o ع 1.6|oo و 0|ou و 0|u - .3|u و .3|u أ .5 ^|uu و 0
    il ال .4|el ال .4|al ال .2|ai ي 0|ai أي 0 ^|ay أي 0 ^|ai اي .5|ay ي 0|ay اي .4|ei ي 0|ey ي 0|aw و 0|au و 0|aw او .5|ow و .3
    """

    private static let prefixes: [([UInt8], String)] = [
        ("wal", "وال"), ("wil", "وال"), ("wel", "وال"),
        ("bil", "بال"), ("bel", "بال"), ("bal", "بال"),
        ("lil", "لل"), ("fil", "فال"),
        ("al", "ال"), ("el", "ال"), ("il", "ال"),
        ("wa", "و"), ("w", "و"),
        ("bi", "ب"), ("b", "ب"),
        ("li", "ل"), ("l", "ل"),
        ("fa", "ف"), ("f", "ف")
    ].map { (Array($0.0.utf8), $0.1) }

    // High-frequency colloquial Arabizi words missing or severely under-represented in OpenSubtitles MSA corpus.
    public static let colloquialSupplement: [(String, Double)] = [
        ("كيفك", 40000),
        ("كيفكم", 15000),
        ("انشالله", 60000),
        ("ماشالله", 50000),
        ("يلا", 60000),
        ("شلونك", 18000),
        ("ازيك", 18000),
        ("عشان", 45000),
        ("معلش", 20000),
        ("تسلم", 25000),
        ("مبروك", 30000),
        ("حبيبتي", 35000),
        ("طيارة", 15000)
    ]

    // Iconic multi-word Arabizi expressions mapped as extra ranked suggestions.
    private static let phraseExtras: [String: [String]] = [
        "inshallah": ["إن شاء الله", "انشالله"],
        "insha2allah": ["إن شاء الله", "انشالله"],
        "inshaallah": ["إن شاء الله", "انشالله"],
        "mashallah": ["ما شاء الله", "ماشالله"],
        "masha2allah": ["ما شاء الله", "ماشالله"],
        "mashaallah": ["ما شاء الله", "ماشالله"],
        "alhamdulillah": ["الحمد لله", "الحمدلله"],
        "el7amdulillah": ["الحمد لله", "الحمدلله"],
        "7amdulillah": ["الحمد لله", "الحمدلله"],
        "assalamualaikum": ["السلام عليكم"],
        "salamo3alaikom": ["السلام عليكم"]
    ]

    private static let maxCost: Double = 4.0

    private let root = TrieNode()
    private let rulesByFirstByte: [[TranslitRule]]
    private let includeColloquialSupplement: Bool

    public init(wordsText: String, rules: [TranslitRule]? = nil, includeColloquialSupplement: Bool = true) {
        self.includeColloquialSupplement = includeColloquialSupplement
        let parsedRules = rules ?? Self.parseRules(Self.defaultRulesSpec)
        var byByte = Array(repeating: [TranslitRule](), count: 128)
        for rule in parsedRules {
            if let first = rule.latin.first, first < 128 {
                byByte[Int(first)].append(rule)
            }
        }
        self.rulesByFirstByte = byByte

        // Load dictionary trie from wordsText ("word freq" per line)
        wordsText.enumerateLines { line, _ in
            guard let spaceIdx = line.firstIndex(of: " ") else { return }
            let word = line[..<spaceIdx]
            guard !word.isEmpty, Self.isPureArabicWord(word) else { return }
            let freqStr = line[line.index(after: spaceIdx)...]
            guard let freq = Double(freqStr), freq > 0 else { return }
            self.insert(word: word, freq: freq)
        }

        if includeColloquialSupplement {
            for (word, freq) in Self.colloquialSupplement {
                self.insertMax(word: word[...], freq: freq)
            }
        }
    }

    public static func parseRules(_ spec: String) -> [TranslitRule] {
        var out: [TranslitRule] = []
        let lines = spec.split(whereSeparator: { $0 == "|" || $0 == "\n" })
        for raw in lines {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            let parts = trimmed.split(separator: " ")
            guard parts.count >= 3, let cost = Double(parts[2]) else { continue }
            let anchor: TranslitRule.Anchor
            if parts.count >= 4 {
                if parts[3] == "^" { anchor = .start }
                else if parts[3] == "$" { anchor = .end }
                else { anchor = .any }
            } else {
                anchor = .any
            }
            out.append(TranslitRule(latin: String(parts[0]), arabic: String(parts[1]), cost: cost, anchor: anchor))
        }
        return out
    }

    @inline(__always)
    private static func isPureArabicWord(_ s: Substring) -> Bool {
        for scalar in s.unicodeScalars {
            let v = scalar.value
            // Matches /[ء-ي]+/ (U+0621 ... U+064A)
            if v < 0x0621 || v > 0x064A {
                return false
            }
        }
        return true
    }

    @inline(__always)
    private static func isVowel(_ b: UInt8) -> Bool {
        return b == 97 || b == 101 || b == 105 || b == 111 || b == 117 // a e i o u
    }

    @inline(__always)
    private static func isAllDigits(_ bytes: [UInt8]) -> Bool {
        guard !bytes.isEmpty else { return false }
        for b in bytes {
            if b < 48 || b > 57 { return false }
        }
        return true
    }

    private func insert(word: Substring, freq: Double) {
        var node = root
        for ch in word {
            if let next = node.children[ch] {
                node = next
            } else {
                let next = TrieNode()
                node.children[ch] = next
                node = next
            }
        }
        node.freq = freq
    }

    private func insertMax(word: Substring, freq: Double) {
        var node = root
        for ch in word {
            if let next = node.children[ch] {
                node = next
            } else {
                let next = TrieNode()
                node.children[ch] = next
                node = next
            }
        }
        if freq > node.freq {
            node.freq = freq
        }
    }

    @inline(__always)
    private func matchesRule(_ rule: TranslitRule, in bytes: [UInt8], at i: Int) -> Bool {
        let len = rule.latin.count
        if i + len > bytes.count { return false }
        for k in 0..<len {
            if bytes[i + k] != rule.latin[k] { return false }
        }
        if rule.arabic.isEmpty {
            // A vowel at the start or next to another vowel needs a letter.
            if i == 0 { return false }
            if Self.isVowel(bytes[i - 1]) { return false }
            if i + 1 < bytes.count && Self.isVowel(bytes[i + 1]) { return false }
        }
        switch rule.anchor {
        case .any: return true
        case .start: return i == 0
        case .end: return i + len == bytes.count
        }
    }

    private func search(_ bytes: [UInt8]) -> [String: Double] {
        var found: [String: Double] = [:]
        let count = bytes.count

        func walk(_ i: Int, _ node: TrieNode, _ out: String, _ cost: Double) {
            if cost > Self.maxCost { return }
            if i == count {
                if node.freq > 0 {
                    let score = log(node.freq) - 3.0 * cost
                    if let existing = found[out] {
                        if score > existing { found[out] = score }
                    } else {
                        found[out] = score
                    }
                }
                return
            }

            let doubled = (i + 1 < count && bytes[i] == bytes[i + 1] && !Self.isVowel(bytes[i]))
            let skipEnd = doubled ? 1 : 0
            for d in 0...skipEnd {
                let pos = i + d
                let firstByte = bytes[pos]
                guard firstByte < 128 else { continue }
                let candidates = rulesByFirstByte[Int(firstByte)]
                for r in candidates {
                    guard matchesRule(r, in: bytes, at: pos) else { continue }
                    var n: TrieNode? = node
                    for ch in r.arabic {
                        n = n?.children[ch]
                        if n == nil { break }
                    }
                    guard let nextNode = n else { continue }
                    let j = pos + r.latin.count
                    let dropEnd = (r.arabic.isEmpty && j == count) ? 0.5 : 0.0
                    let nextCost = cost + r.cost + dropEnd + (d != 0 ? 0.2 : 0.0)
                    walk(j, nextNode, out + r.arabicString, nextCost)
                }
            }
        }

        walk(0, root, "", 0.0)
        return found
    }

    private func spell(_ bytes: [UInt8]) -> String {
        let n = bytes.count
        var best = Array(repeating: "", count: n + 1)
        var cost = Array(repeating: Double.infinity, count: n + 1)
        cost[0] = 0.0

        for i in 0..<n {
            if cost[i].isInfinite { continue }
            let firstByte = bytes[i]
            if firstByte < 128 {
                for r in rulesByFirstByte[Int(firstByte)] {
                    guard matchesRule(r, in: bytes, at: i) else { continue }
                    let j = i + r.latin.count
                    let c = cost[i] + r.cost
                    if c < cost[j] {
                        cost[j] = c
                        best[j] = best[i] + r.arabicString
                    }
                }
            }
            // Unknown character: keep it.
            if cost[i + 1].isInfinite {
                cost[i + 1] = cost[i] + 5.0
                best[i + 1] = best[i] + String(UnicodeScalar(firstByte))
            }
        }
        return best[n]
    }

    public func suggest(_ latin: String, limit: Int = 8) -> [String] {
        let lower = latin.lowercased()
        let bytes = Array(lower.utf8)
        if bytes.isEmpty || Self.isAllDigits(bytes) {
            return [latin]
        }

        var found = search(bytes)

        for (prefixBytes, arPrefix) in Self.prefixes {
            guard bytes.count - prefixBytes.count >= 2 else { continue }
            var matches = true
            for k in 0..<prefixBytes.count {
                if bytes[k] != prefixBytes[k] { matches = false; break }
            }
            guard matches else { continue }

            let rest = Array(bytes[prefixBytes.count...])
            let subFound = search(rest)
            let isAlOrL = arPrefix.hasSuffix("ال") || arPrefix == "ل"
            for (w, score) in subFound {
                if isAlOrL && w.hasPrefix("ال") { continue }
                let combined = arPrefix + w
                let adjusted = score - 3.0
                if let existing = found[combined], existing >= adjusted {
                    continue
                }
                found[combined] = adjusted
            }
        }

        var out = found
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.key < rhs.key
            }
            .map(\.key)

        if includeColloquialSupplement, let extras = Self.phraseExtras[lower] {
            for phrase in extras.reversed() {
                if let idx = out.firstIndex(of: phrase) {
                    out.remove(at: idx)
                }
                out.insert(phrase, at: 0)
            }
        }

        let fallback = spell(bytes)
        if !fallback.isEmpty && !out.contains(fallback) {
            out.append(fallback)
        }

        if out.count > limit {
            return Array(out.prefix(limit))
        }
        return out
    }
}
