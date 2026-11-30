import Cocoa
import InputMethodKit
import ArabiziCore

private func loadDictionaryText() -> String {
    if let url = Bundle.main.url(forResource: "words", withExtension: "txt"),
       let text = try? String(contentsOf: url, encoding: .utf8) {
        return text
    }
    return ""
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

ArabiziShared.transliterator = Transliterator(wordsText: loadDictionaryText())

let connectionName = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String
    ?? "com.arabizi.inputmethod.Arabizi_Connection"
let bundleID = Bundle.main.bundleIdentifier
    ?? "com.arabizi.inputmethod.Arabizi"

if CommandLine.arguments.contains("--self-test") {
    let code = MainActor.assumeIsolated {
        SelfTestRunner.run(connectionName: connectionName, bundleID: bundleID)
    }
    exit(code)
}

// Keep a strong global reference to the IMKServer for the lifetime of the process.
let server = IMKServer(name: connectionName, bundleIdentifier: bundleID)
withExtendedLifetime(server) {
    app.run()
}
