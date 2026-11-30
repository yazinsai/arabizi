import Cocoa
import InputMethodKit
import ArabiziCore

enum ArabiziShared {
    nonisolated(unsafe) static var transliterator: Transliterator!
}

private enum PrefKeys {
    static let arabicPunctuation = "ArabiziArabicPunctuation"
}

@objc(ArabiziInputController)
final class ArabiziInputController: IMKInputController {
    private let session: InputSession
    private weak var lastClient: AnyObject?

    override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        let engine = ArabiziShared.transliterator ?? Transliterator(wordsText: "")
        self.session = InputSession(transliterator: engine)
        if UserDefaults.standard.object(forKey: PrefKeys.arabicPunctuation) != nil {
            self.session.arabicPunctuationEnabled = UserDefaults.standard.bool(forKey: PrefKeys.arabicPunctuation)
        }
        super.init(server: server, delegate: delegate, client: inputClient)
    }

    override func recognizedEvents(_ sender: Any!) -> Int {
        return Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event = event, event.type == .keyDown else {
            return false
        }
        lastClient = sender as AnyObject?

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let hasModifier = !flags.intersection([.command, .control, .option]).isEmpty
        let hasShift = flags.contains(.shift)

        let input = KeyInput(
            keyCode: event.keyCode,
            characters: event.characters,
            hasCommandOrControlOrOption: hasModifier,
            hasShift: hasShift
        )

        let action = session.handle(input)
        return apply(action, client: sender)
    }

    override func commitComposition(_ sender: Any!) {
        if let text = session.commitCurrentComposition(), !text.isEmpty {
            insertText(text, client: sender)
        } else {
            clearMarkedText(client: sender)
        }
        MainActor.assumeIsolated {
            CandidatePanel.shared.hide()
        }
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        lastClient = sender as AnyObject?
        // Always receive U.S. QWERTY Latin characters even if the user switched from an Arabic layout.
        resolveClient(sender)?.overrideKeyboard(withKeyboardNamed: "com.apple.keylayout.US")
    }

    override func deactivateServer(_ sender: Any!) {
        commitComposition(sender)
        MainActor.assumeIsolated {
            CandidatePanel.shared.hide()
        }
        super.deactivateServer(sender)
    }

    override func composedString(_ sender: Any!) -> Any! {
        guard session.isComposing else { return "" }
        if session.selectedIndex >= 0 && session.selectedIndex < session.candidates.count {
            return session.candidates[session.selectedIndex].text
        }
        return session.buffer
    }

    override func originalString(_ sender: Any!) -> NSAttributedString! {
        NSAttributedString(string: session.buffer)
    }

    override func menu() -> NSMenu! {
        let menu = NSMenu(title: "Arabizi")

        let toggleItem = NSMenuItem(
            title: session.isArabicEnabled ? "Arabizi Active (عربي)" : "Arabizi Paused (Latin)",
            action: #selector(toggleArabicMode(_:)),
            keyEquivalent: ""
        )
        toggleItem.target = self
        toggleItem.state = session.isArabicEnabled ? .on : .off
        menu.addItem(toggleItem)

        let punctItem = NSMenuItem(
            title: "Arabic Punctuation (، ؟ ؛)",
            action: #selector(toggleArabicPunctuation(_:)),
            keyEquivalent: ""
        )
        punctItem.target = self
        punctItem.state = session.arabicPunctuationEnabled ? .on : .off
        menu.addItem(punctItem)

        menu.addItem(.separator())

        let helpItem = NSMenuItem(
            title: "Space: accept · ↑↓ / Tab: pick · Esc: keep Latin",
            action: nil,
            keyEquivalent: ""
        )
        helpItem.isEnabled = false
        menu.addItem(helpItem)

        return menu
    }

    @objc private func toggleArabicMode(_ sender: Any?) {
        if session.isComposing, let client = lastClient {
            commitComposition(client)
        }
        session.isArabicEnabled.toggle()
    }

    @objc private func toggleArabicPunctuation(_ sender: Any?) {
        session.arabicPunctuationEnabled.toggle()
        UserDefaults.standard.set(session.arabicPunctuationEnabled, forKey: PrefKeys.arabicPunctuation)
    }

    private func apply(_ action: InputAction, client sender: Any!) -> Bool {
        switch action {
        case .passThrough:
            return false

        case .cancel:
            clearMarkedText(client: sender)
            MainActor.assumeIsolated {
                CandidatePanel.shared.hide()
            }
            return true

        case let .update(markedText, rawLatin, candidates, selectedIndex):
            setMarkedText(markedText, client: sender)
            if candidates.count > 1 {
                let rect = caretRect(for: sender)
                nonisolated(unsafe) weak let weakSelf = self
                MainActor.assumeIsolated {
                    CandidatePanel.shared.show(
                        rawLatin: rawLatin,
                        candidates: candidates,
                        selectedIndex: selectedIndex,
                        caretRect: rect
                    ) { pickedIndex in
                        guard let controller = weakSelf else { return }
                        controller.handlePanelSelection(at: pickedIndex)
                    }
                }
            } else {
                MainActor.assumeIsolated {
                    CandidatePanel.shared.hide()
                }
            }
            return true

        case let .commit(text, passThrough):
            insertText(text, client: sender)
            MainActor.assumeIsolated {
                CandidatePanel.shared.hide()
            }
            return !passThrough
        }
    }

    private func resolveClient(_ sender: Any!) -> (any IMKTextInput)? {
        if let textInput = sender as? (any IMKTextInput) {
            return textInput
        }
        return self.client()
    }

    private func handlePanelSelection(at index: Int) {
        let targetClient: Any! = lastClient ?? self.client()
        guard targetClient != nil else { return }
        let pickedAction = session.selectCandidate(at: index, commitWithSpace: true)
        _ = apply(pickedAction, client: targetClient)
    }

    private func setMarkedText(_ text: String, client sender: Any!) {
        guard let textInput = resolveClient(sender) else { return }
        let utf16Length = (text as NSString).length
        let attrs = mark(forStyle: Int(kTSMHiliteSelectedRawText), at: NSRange(location: 0, length: utf16Length))
            as? [NSAttributedString.Key: Any]
            ?? [.underlineStyle: NSUnderlineStyle.single.rawValue]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        textInput.setMarkedText(
            attributed,
            selectionRange: NSRange(location: utf16Length, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: NSNotFound)
        )
    }

    private func clearMarkedText(client sender: Any!) {
        guard let textInput = resolveClient(sender) else { return }
        textInput.setMarkedText(
            "",
            selectionRange: NSRange(location: 0, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: NSNotFound)
        )
    }

    private func insertText(_ text: String, client sender: Any!) {
        guard let textInput = resolveClient(sender) else { return }
        textInput.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
    }

    private func caretRect(for sender: Any!) -> NSRect {
        guard let textInput = resolveClient(sender) else { return .zero }
        var lineRect = NSRect.zero
        _ = textInput.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        if lineRect != .zero {
            return lineRect
        }
        return textInput.firstRect(forCharacterRange: NSRange(location: 0, length: 0), actualRange: nil)
    }
}
