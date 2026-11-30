import Foundation

public struct Candidate: Equatable, Sendable {
    public let text: String
    public let isLatinFallback: Bool

    public init(text: String, isLatinFallback: Bool = false) {
        self.text = text
        self.isLatinFallback = isLatinFallback
    }
}

public enum InputAction: Equatable, Sendable {
    case passThrough
    case update(markedText: String, rawLatin: String, candidates: [Candidate], selectedIndex: Int)
    case commit(text: String, passThrough: Bool)
    case cancel
}

public struct KeyInput: Equatable, Sendable {
    public let keyCode: UInt16
    public let characters: String?
    public let hasCommandOrControlOrOption: Bool
    public let hasShift: Bool

    public init(
        keyCode: UInt16,
        characters: String?,
        hasCommandOrControlOrOption: Bool = false,
        hasShift: Bool = false
    ) {
        self.keyCode = keyCode
        self.characters = characters
        self.hasCommandOrControlOrOption = hasCommandOrControlOrOption
        self.hasShift = hasShift
    }

    // Standard macOS virtual key codes
    public static let keyReturn: UInt16 = 36
    public static let keyTab: UInt16 = 48
    public static let keySpace: UInt16 = 49
    public static let keyDelete: UInt16 = 51
    public static let keyEscape: UInt16 = 53
    public static let keyEnterNumpad: UInt16 = 76
    public static let keyLeftArrow: UInt16 = 123
    public static let keyRightArrow: UInt16 = 124
    public static let keyDownArrow: UInt16 = 125
    public static let keyUpArrow: UInt16 = 126
}

public final class InputSession {
    public private(set) var buffer: String = ""
    public private(set) var candidates: [Candidate] = []
    public private(set) var selectedIndex: Int = 0
    public var arabicPunctuationEnabled: Bool = true
    public var isArabicEnabled: Bool = true

    private let transliterator: Transliterator
    // Strictly in-memory session preferences (never persisted to disk).
    private var sessionPicks: [String: String] = [:]

    private static let arabicPunctuation: [Character: String] = [
        ",": "،",
        "?": "؟",
        ";": "؛"
    ]

    public init(transliterator: Transliterator) {
        self.transliterator = transliterator
    }

    public var isComposing: Bool {
        !buffer.isEmpty
    }

    public var shouldShowCandidates: Bool {
        isComposing && candidates.count > 1
    }

    public func handle(_ input: KeyInput) -> InputAction {
        // Never intercept Command/Control/Option shortcuts.
        if input.hasCommandOrControlOrOption {
            return .passThrough
        }

        if !isArabicEnabled {
            if isComposing {
                let text = buffer
                clear()
                return .commit(text: text, passThrough: true)
            }
            return .passThrough
        }

        if isComposing {
            return handleWhileComposing(input)
        } else {
            return handleWhileIdle(input)
        }
    }

    public func selectCandidate(at index: Int, commitWithSpace: Bool = false) -> InputAction {
        guard isComposing, index >= 0, index < candidates.count else {
            return .passThrough
        }
        selectedIndex = index
        return commitSelected(suffix: commitWithSpace ? " " : "", passThrough: false)
    }

    public func commitCurrentComposition() -> String? {
        guard isComposing else { return nil }
        let selected = currentSelectedCandidate
        recordPickIfExplicit(selected)
        clear()
        return selected.text
    }

    public func reset() {
        clear()
    }

    private var currentSelectedCandidate: Candidate {
        if selectedIndex >= 0 && selectedIndex < candidates.count {
            return candidates[selectedIndex]
        }
        return Candidate(text: buffer, isLatinFallback: true)
    }

    private func handleWhileIdle(_ input: KeyInput) -> InputAction {
        guard let chars = input.characters, chars.count == 1, let ch = chars.first else {
            return .passThrough
        }

        if Self.isCompositionStartCharacter(ch) {
            buffer = String(ch)
            recomputeCandidates()
            return updateAction()
        }

        if arabicPunctuationEnabled, let mapped = Self.arabicPunctuation[ch] {
            return .commit(text: mapped, passThrough: false)
        }

        return .passThrough
    }

    private func handleWhileComposing(_ input: KeyInput) -> InputAction {
        switch input.keyCode {
        case KeyInput.keySpace:
            return commitSelected(suffix: " ", passThrough: false)

        case KeyInput.keyReturn, KeyInput.keyEnterNumpad:
            return commitSelected(suffix: "", passThrough: false)

        case KeyInput.keyEscape:
            let raw = buffer
            clear()
            return .commit(text: raw, passThrough: false)

        case KeyInput.keyDelete:
            buffer.removeLast()
            if buffer.isEmpty {
                clear()
                return .cancel
            }
            recomputeCandidates()
            return updateAction()

        case KeyInput.keyDownArrow:
            guard !candidates.isEmpty else { return .passThrough }
            selectedIndex = (selectedIndex + 1) % candidates.count
            return updateAction()

        case KeyInput.keyUpArrow:
            guard !candidates.isEmpty else { return .passThrough }
            selectedIndex = (selectedIndex - 1 + candidates.count) % candidates.count
            return updateAction()

        case KeyInput.keyTab:
            guard !candidates.isEmpty else { return .passThrough }
            if input.hasShift {
                selectedIndex = (selectedIndex - 1 + candidates.count) % candidates.count
            } else {
                selectedIndex = (selectedIndex + 1) % candidates.count
            }
            return updateAction()

        case KeyInput.keyLeftArrow, KeyInput.keyRightArrow:
            return commitSelected(suffix: "", passThrough: true)

        default:
            break
        }

        guard let chars = input.characters, chars.count == 1, let ch = chars.first else {
            return commitSelected(suffix: "", passThrough: true)
        }

        // Letters always extend the composing Arabizi buffer.
        if Self.isASCIILetter(ch) {
            buffer.append(ch)
            recomputeCandidates()
            return updateAction()
        }

        // Digits: Arabizi digits (2,3,5,6,7,8,9) always extend; any digit extends a pure-digit buffer.
        if Self.isASCIIDigit(ch) {
            if Self.isArabiziDigit(ch) || Self.isAllDigits(buffer) {
                buffer.append(ch)
                recomputeCandidates()
                return updateAction()
            } else {
                return commitSelected(suffix: String(ch), passThrough: false)
            }
        }

        // Apostrophe extends emphatic digraphs: 3', 6', 7', 9'
        if ch == "'", let last = buffer.last, (last == "3" || last == "6" || last == "7" || last == "9") {
            buffer.append(ch)
            recomputeCandidates()
            return updateAction()
        }

        // Printable ASCII punctuation/symbols commit current candidate and emit the character.
        if let scalar = ch.unicodeScalars.first, scalar.value >= 0x20 && scalar.value < 0x7F {
            let selected = currentSelectedCandidate
            let suffix: String
            if arabicPunctuationEnabled && !selected.isLatinFallback, let mapped = Self.arabicPunctuation[ch] {
                suffix = mapped
            } else {
                suffix = String(ch)
            }
            return commitSelected(suffix: suffix, passThrough: false)
        }

        return commitSelected(suffix: "", passThrough: true)
    }

    private func recomputeCandidates() {
        let lower = buffer.lowercased()
        let rawSuggestions = transliterator.suggest(buffer, limit: 7)

        if Self.isAllDigits(buffer) {
            // Pure numbers stay numbers with no intrusive candidate list.
            candidates = [Candidate(text: buffer, isLatinFallback: true)]
            selectedIndex = 0
            return
        }

        var ordered: [String] = []
        if let picked = sessionPicks[lower] {
            ordered.append(picked)
        }
        for s in rawSuggestions where !ordered.contains(s) {
            ordered.append(s)
        }

        var built = ordered.map { Candidate(text: $0, isLatinFallback: $0 == buffer) }
        if !built.contains(where: { $0.text == buffer }) {
            built.append(Candidate(text: buffer, isLatinFallback: true))
        }
        candidates = built
        selectedIndex = 0
    }

    private func updateAction() -> InputAction {
        let marked = currentSelectedCandidate.text
        return .update(
            markedText: marked,
            rawLatin: buffer,
            candidates: candidates,
            selectedIndex: selectedIndex
        )
    }

    private func commitSelected(suffix: String, passThrough: Bool) -> InputAction {
        let selected = currentSelectedCandidate
        recordPickIfExplicit(selected)
        clear()
        return .commit(text: selected.text + suffix, passThrough: passThrough)
    }

    private func recordPickIfExplicit(_ selected: Candidate) {
        guard !selected.isLatinFallback, selectedIndex > 0 else { return }
        let lower = buffer.lowercased()
        guard !lower.isEmpty else { return }
        sessionPicks[lower] = selected.text
    }

    private func clear() {
        buffer = ""
        candidates = []
        selectedIndex = 0
    }

    @inline(__always)
    private static func isASCIILetter(_ ch: Character) -> Bool {
        guard let v = ch.asciiValue else { return false }
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
    }

    @inline(__always)
    private static func isASCIIDigit(_ ch: Character) -> Bool {
        guard let v = ch.asciiValue else { return false }
        return v >= 48 && v <= 57
    }

    @inline(__always)
    private static func isArabiziDigit(_ ch: Character) -> Bool {
        switch ch {
        case "2", "3", "5", "6", "7", "8", "9": return true
        default: return false
        }
    }

    @inline(__always)
    private static func isCompositionStartCharacter(_ ch: Character) -> Bool {
        isASCIILetter(ch) || isArabiziDigit(ch)
    }

    @inline(__always)
    private static func isAllDigits(_ s: String) -> Bool {
        guard !s.isEmpty else { return false }
        return s.allSatisfy(isASCIIDigit)
    }
}
