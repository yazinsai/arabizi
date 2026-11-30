import XCTest
import Foundation
@testable import ArabiziCore

final class ArabiziCoreTests: XCTestCase {
    private static func repoRoot() -> URL {
        // .../arabizi/macos/Tests/ArabiziCoreTests/ArabiziCoreTests.swift -> .../arabizi
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func loadWordsText() throws -> String {
        let url = repoRoot().appendingPathComponent("words.txt")
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testCoreTransliterationMatchesReference() throws {
        let engine = Transliterator(wordsText: try Self.loadWordsText())
        let expected: [(String, String)] = [
            ("salam", "سلام"),
            ("marhaba", "مرحبا"),
            ("mar7aba", "مرحبا"),
            ("shukran", "شكراً"),
            ("7abibi", "حبيبي"),
            ("3arabi", "عربي"),
            ("kaifak", "كيفك"),
            ("kifak", "كيفك"),
            ("ya3ni", "يعني"),
            ("b5air", "بخير"),
            ("kteer", "كتير"),
            ("bil3arabi", "بالعربي"),
            ("lil3amal", "للعمل"),
            ("3'ali", "غالي"),
            ("alyom", "اليوم"),
            ("sayyara", "سيارة"),
            ("yalla", "يلا"),
            ("inshallah", "إن شاء الله"),
            ("mashallah", "ما شاء الله")
        ]

        for (latin, arabic) in expected {
            let results = engine.suggest(latin)
            XCTAssertEqual(results.first, arabic, "Failed for \(latin): got \(results)")
        }

        XCTAssertEqual(engine.suggest("2024"), ["2024"])
        XCTAssertEqual(engine.suggest("xqzv").count, 1)
    }

    func testSpaceAcceptsTopSuggestionAndInsertsSpace() throws {
        let engine = Transliterator(wordsText: try Self.loadWordsText())
        let session = InputSession(transliterator: engine)

        for ch in "mar7aba" {
            let action = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
            guard case .update = action else {
                XCTFail("Expected update while typing mar7aba, got \(action)")
                return
            }
        }

        XCTAssertTrue(session.shouldShowCandidates)
        XCTAssertEqual(session.candidates.first?.text, "مرحبا")

        let commit = session.handle(KeyInput(keyCode: KeyInput.keySpace, characters: " "))
        XCTAssertEqual(commit, .commit(text: "مرحبا ", passThrough: false))
        XCTAssertFalse(session.isComposing)
    }

    func testExplicitSelectionViaArrowsAndClickAndSessionLearning() throws {
        let engine = Transliterator(wordsText: try Self.loadWordsText())
        let session = InputSession(transliterator: engine)

        // Type "salam" -> ["سلام", "سلم", "سالم", ..., "salam"]
        for ch in "salam" {
            _ = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
        }
        XCTAssertGreaterThanOrEqual(session.candidates.count, 3)
        let second = session.candidates[1].text
        XCTAssertEqual(second, "سلم")

        // Press Down Arrow to select alternative #2 ("سلم")
        let down = session.handle(KeyInput(keyCode: KeyInput.keyDownArrow, characters: nil))
        guard case let .update(marked, _, _, idx) = down else {
            XCTFail("Expected update on Down arrow")
            return
        }
        XCTAssertEqual(idx, 1)
        XCTAssertEqual(marked, "سلم")

        // Space commits selected alternative + space
        let commit = session.handle(KeyInput(keyCode: KeyInput.keySpace, characters: " "))
        XCTAssertEqual(commit, .commit(text: "سلم ", passThrough: false))

        // Session learning remembers explicit pick next time in this session
        for ch in "salam" {
            _ = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
        }
        XCTAssertEqual(session.candidates.first?.text, "سلم")

        // Click selection commits chosen item without trailing space
        let clickCommit = session.selectCandidate(at: 1, commitWithSpace: false)
        XCTAssertEqual(clickCommit, .commit(text: "سلام", passThrough: false))
    }

    func testLeadingDigitWord7abibiAndPureNumbers2024() throws {
        let engine = Transliterator(wordsText: try Self.loadWordsText())
        let session = InputSession(transliterator: engine)

        // Pure number 2024 stays 2024 with no popup
        for ch in "2024" {
            _ = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
        }
        XCTAssertFalse(session.shouldShowCandidates)
        let numCommit = session.handle(KeyInput(keyCode: KeyInput.keySpace, characters: " "))
        XCTAssertEqual(numCommit, .commit(text: "2024 ", passThrough: false))

        // 7abibi starts with Arabizi digit 7 then letters -> حبيبي
        for ch in "7abibi" {
            _ = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
        }
        XCTAssertTrue(session.shouldShowCandidates)
        XCTAssertEqual(session.candidates.first?.text, "حبيبي")
        let wordCommit = session.handle(KeyInput(keyCode: KeyInput.keySpace, characters: " "))
        XCTAssertEqual(wordCommit, .commit(text: "حبيبي ", passThrough: false))
    }

    func testEscapeKeepsLatinAndBackspaceEditsRawBuffer() throws {
        let engine = Transliterator(wordsText: try Self.loadWordsText())
        let session = InputSession(transliterator: engine)

        for ch in "macOS" {
            _ = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
        }
        let esc = session.handle(KeyInput(keyCode: KeyInput.keyEscape, characters: "\u{1b}"))
        XCTAssertEqual(esc, .commit(text: "macOS", passThrough: false))

        // Backspace edits Latin buffer
        for ch in "salama" {
            _ = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
        }
        let bs = session.handle(KeyInput(keyCode: KeyInput.keyDelete, characters: "\u{7f}"))
        guard case let .update(_, raw, candidates, _) = bs else {
            XCTFail("Expected update after backspace")
            return
        }
        XCTAssertEqual(raw, "salam")
        XCTAssertEqual(candidates.first?.text, "سلام")
    }

    func testDigraphApostrophePunctuationAndShortcuts() throws {
        let engine = Transliterator(wordsText: try Self.loadWordsText())
        let session = InputSession(transliterator: engine)

        // 3'ali -> غالي, followed by '?' -> '؟'
        for ch in "3'ali" {
            _ = session.handle(KeyInput(keyCode: 0, characters: String(ch)))
        }
        let punct = session.handle(KeyInput(keyCode: 0, characters: "?"))
        XCTAssertEqual(punct, .commit(text: "غالي؟", passThrough: false))

        // Command shortcuts pass through untouched
        let cmdC = session.handle(KeyInput(keyCode: 8, characters: "c", hasCommandOrControlOrOption: true))
        XCTAssertEqual(cmdC, .passThrough)
    }
}
