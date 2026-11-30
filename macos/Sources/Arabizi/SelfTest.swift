import Cocoa
import InputMethodKit
import ArabiziCore

@MainActor
private final class TextViewIMKClient: NSObject, @preconcurrency IMKTextInput {
    let textView: NSTextView
    var lastOverriddenKeyboard: String?

    init(textView: NSTextView) {
        self.textView = textView
        super.init()
    }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        textView.insertText(string as Any, replacementRange: replacementRange)
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        textView.setMarkedText(string as Any, selectedRange: selectionRange, replacementRange: replacementRange)
    }

    func selectedRange() -> NSRange {
        textView.selectedRange()
    }

    func markedRange() -> NSRange {
        textView.markedRange()
    }

    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        textView.attributedSubstring(forProposedRange: range, actualRange: nil)
    }

    func length() -> Int {
        (textView.string as NSString).length
    }

    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        textView.firstRect(forCharacterRange: aRange, actualRange: actualRange)
    }

    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode, inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int {
        textView.characterIndexForInsertion(at: point)
    }

    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        let rect = textView.firstRect(forCharacterRange: NSRange(location: max(0, index), length: 0), actualRange: nil)
        lineRect?.pointee = rect
        return [:]
    }

    func validAttributesForMarkedText() -> [Any]! {
        textView.validAttributesForMarkedText()
    }

    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {
        lastOverriddenKeyboard = keyboardUniqueName
    }

    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { "com.apple.TextEdit" }
    func windowLevel() -> CGWindowLevel { 0 }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "self-test-client" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! {
        let ns = textView.string as NSString
        guard range.location != NSNotFound, range.location + range.length <= ns.length else { return "" }
        return ns.substring(with: range)
    }
    func rect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        textView.firstRect(forCharacterRange: aRange, actualRange: actualRange)
    }
}

@MainActor
enum SelfTestRunner {
    static func run(connectionName: String, bundleID: String) -> Int32 {
        func check(_ cond: Bool, _ msg: String) {
            if !cond {
                fputs("FAIL: \(msg)\n", stderr)
                exit(1)
            }
            print("PASS: \(msg)")
        }

        // 1. Verify bundle resources
        let wordsURL = Bundle.main.url(forResource: "words", withExtension: "txt")
        check(wordsURL != nil, "Bundle resource words.txt present")
        let iconURL = Bundle.main.url(forResource: "Arabizi", withExtension: "tiff")
        check(iconURL != nil, "Bundle resource Arabizi.tiff present")
        let iconImg = iconURL.flatMap { NSImage(contentsOf: $0) }
        check(iconImg != nil, "Arabizi.tiff loads as valid NSImage")

        // 2. Verify ObjC class resolution and IMKServer initialization
        let controllerClass: AnyClass? = NSClassFromString("ArabiziInputController")
        check(controllerClass === ArabiziInputController.self, "NSClassFromString resolves ArabiziInputController")

        let server = IMKServer(name: connectionName, bundleIdentifier: bundleID)
        check(server != nil, "IMKServer initialized for \(connectionName)")

        // 3. Spin up real AppKit NSWindow + NSTextView client (offscreen / minimal)
        let window = NSWindow(
            contentRect: NSRect(x: 200, y: 200, width: 420, height: 180),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 180))
        window.contentView = textView

        let client = TextViewIMKClient(textView: textView)
        guard let controller = ArabiziInputController(server: server, delegate: nil, client: nil) else {
            fputs("FAIL: Could not instantiate ArabiziInputController\n", stderr)
            return 1
        }
        controller.activateServer(client)
        check(client.lastOverriddenKeyboard == "com.apple.keylayout.US", "activateServer overrides underlying keyboard to U.S. QWERTY")

        func keyEvent(_ chars: String, keyCode: UInt16 = 0, modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                characters: chars,
                charactersIgnoringModifiers: chars,
                isARepeat: false,
                keyCode: keyCode
            )!
        }

        func typeString(_ s: String) {
            for ch in s {
                let handled = controller.handle(keyEvent(String(ch)), client: client)
                check(handled, "Handled character '\(ch)'")
            }
        }

        // Case A: mar7aba + Space -> "مرحبا "
        typeString("mar7aba")
        check(textView.hasMarkedText(), "mar7aba has live inline marked text")
        check((controller.composedString(client) as? String) == "مرحبا", "mar7aba marked text is مرحبا")
        check(CandidatePanel.shared.isVisible, "CandidatePanel visible for ambiguous word mar7aba")
        check(controller.handle(keyEvent(" ", keyCode: KeyInput.keySpace), client: client), "Space handled for mar7aba")
        check(!CandidatePanel.shared.isVisible, "CandidatePanel hides after commit")
        check(textView.string == "مرحبا ", "NSTextView received 'مرحبا ' (got '\(textView.string)')")

        // Case B: 7abibi + Space -> "حبيبي "
        typeString("7abibi")
        check((controller.composedString(client) as? String) == "حبيبي", "7abibi marked text is حبيبي")
        _ = controller.handle(keyEvent(" ", keyCode: KeyInput.keySpace), client: client)
        check(textView.string == "مرحبا حبيبي ", "NSTextView received 'مرحبا حبيبي ' (got '\(textView.string)')")

        // Case C: Explicit alternative selection via DownArrow + Space on "salam"
        typeString("salam")
        check((controller.composedString(client) as? String) == "سلام", "salam default candidate is سلام")
        _ = controller.handle(keyEvent("", keyCode: KeyInput.keyDownArrow), client: client)
        check((controller.composedString(client) as? String) == "سلم", "DownArrow switches marked text to سلم")
        _ = controller.handle(keyEvent(" ", keyCode: KeyInput.keySpace), client: client)
        check(textView.string == "مرحبا حبيبي سلم ", "Explicit DownArrow selection committed 'سلم ' (got '\(textView.string)')")

        // Case D: Click selection on CandidatePanel for "kitab" -> pick "كتب" (index 1)
        typeString("kitab")
        check(CandidatePanel.shared.isVisible, "CandidatePanel visible for kitab")
        CandidatePanel.shared.triggerSelectionForTesting(at: 1)
        check(!CandidatePanel.shared.isVisible, "CandidatePanel hides after click selection")
        check(textView.string == "مرحبا حبيبي سلم كتب ", "Click selection committed 'كتب ' (got '\(textView.string)')")

        // Case E: Escape keeps raw Latin
        typeString("macOS")
        _ = controller.handle(keyEvent("\u{1b}", keyCode: KeyInput.keyEscape), client: client)
        check(textView.string.hasSuffix(" macOS"), "Escape kept raw Latin 'macOS' (got '\(textView.string)')")

        // Case F: Pure number 2024 stays number without popup
        textView.insertText(" ", replacementRange: NSRange(location: NSNotFound, length: 0))
        typeString("2024")
        check(!CandidatePanel.shared.isVisible, "CandidatePanel stays hidden for pure numbers 2024")
        _ = controller.handle(keyEvent(" ", keyCode: KeyInput.keySpace), client: client)
        check(textView.string.hasSuffix(" 2024 "), "Pure number stayed '2024 '")

        // Case G: Digraph 3'ali + Arabic '?'
        typeString("3'ali")
        _ = controller.handle(keyEvent("?"), client: client)
        check(textView.string.hasSuffix("غالي؟"), "Digraph + punctuation committed 'غالي؟' (got '\(textView.string)')")

        // Case H: Command shortcuts pass through untouched
        let cmdC = controller.handle(keyEvent("c", keyCode: 8, modifiers: [.command]), client: client)
        check(!cmdC, "Cmd+C passed through untouched")

        controller.deactivateServer(client)
        check(!CandidatePanel.shared.isVisible, "CandidatePanel hidden on deactivateServer")

        print("ALL SELF-TESTS PASSED. Final NSTextView text: \(textView.string)")
        return 0
    }
}
