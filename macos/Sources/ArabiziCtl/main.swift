import Foundation
import Carbon

private func sourceID(_ source: TISInputSource) -> String {
    guard let ptr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "" }
    return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
}

private func sourceName(_ source: TISInputSource) -> String {
    guard let ptr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName) else { return "" }
    return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
}

private func sourceBool(_ source: TISInputSource, _ key: CFString) -> Bool {
    guard let ptr = TISGetInputSourceProperty(source, key) else { return false }
    return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue())
}

private func findSource(byID id: String) -> TISInputSource? {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else {
        return nil
    }
    return list.first
}

private func findDisabledSystemKeyboardLayout() -> TISInputSource? {
    if let abc = findSource(byID: "com.apple.keylayout.ABC"),
       !sourceBool(abc, kTISPropertyInputSourceIsEnabled),
       sourceBool(abc, kTISPropertyInputSourceIsEnableCapable) {
        return abc
    }
    let filter = [
        kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
        kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String
    ] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else {
        return nil
    }
    return list.first { src in
        let id = sourceID(src)
        return id.hasPrefix("com.apple.keylayout.")
            && !sourceBool(src, kTISPropertyInputSourceIsEnabled)
            && sourceBool(src, kTISPropertyInputSourceIsEnableCapable)
    }
}

/// Force HIToolbox to rebuild AppleInputSourcesInUIOrderPasteboard and notify
/// TextInputSwitcher / TextInputMenuAgent via public TIS APIs without altering
/// the user's net enabled input sources.
private func refreshInputSourceCache() -> Bool {
    guard let probe = findDisabledSystemKeyboardLayout() else {
        return false
    }
    let enableStatus = TISEnableInputSource(probe)
    guard enableStatus == noErr else {
        return false
    }
    let disableStatus = TISDisableInputSource(probe)
    return disableStatus == noErr
}

let args = Array(CommandLine.arguments.dropFirst())
let cmd = args.first ?? "help"

switch cmd {
case "list":
    let includeAll = args.contains("--all")
    guard let list = TISCreateInputSourceList(nil, includeAll)?.takeRetainedValue() as? [TISInputSource] else {
        exit(1)
    }
    for s in list {
        let id = sourceID(s)
        let name = sourceName(s)
        let enabled = sourceBool(s, kTISPropertyInputSourceIsEnabled)
        let selectable = sourceBool(s, kTISPropertyInputSourceIsSelectCapable)
        if includeAll || enabled {
            print("\(enabled ? "[enabled] " : "[disabled]") \(selectable ? "[sel]" : "     ") \(id)  (\(name))")
        }
    }

case "current":
    if let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() {
        print("\(sourceID(cur))")
    } else {
        fputs("No current keyboard input source\n", stderr)
        exit(1)
    }

case "register":
    guard args.count >= 2 else {
        fputs("Usage: arabizi-ctl register <path-to-app>\n", stderr)
        exit(2)
    }
    let url = URL(fileURLWithPath: args[1]) as CFURL
    let status = TISRegisterInputSource(url)
    if status != noErr {
        fputs("TISRegisterInputSource failed: \(status)\n", stderr)
        exit(1)
    }
    print("Registered: \(args[1])")

case "enable":
    guard args.count >= 2 else {
        fputs("Usage: arabizi-ctl enable <input-source-id>\n", stderr)
        exit(2)
    }
    guard let src = findSource(byID: args[1]) else {
        fputs("Input source not found: \(args[1])\n", stderr)
        exit(1)
    }
    if sourceBool(src, kTISPropertyInputSourceIsEnabled) {
        print("Already enabled: \(args[1])")
        break
    }
    let status = TISEnableInputSource(src)
    if status != noErr {
        fputs("TISEnableInputSource failed: \(status)\n", stderr)
        exit(1)
    }
    print("Enabled: \(args[1])")

case "is-enabled":
    guard args.count >= 2 else {
        fputs("Usage: arabizi-ctl is-enabled <input-source-id>\n", stderr)
        exit(2)
    }
    guard let src = findSource(byID: args[1]),
          sourceBool(src, kTISPropertyInputSourceIsEnabled) else {
        exit(1)
    }
    print("Enabled: \(args[1])")

case "refresh":
    if refreshInputSourceCache() {
        print("Refreshed macOS input source cache")
    } else {
        fputs("Failed to refresh macOS input source cache\n", stderr)
        exit(1)
    }

case "disable":
    guard args.count >= 2 else {
        fputs("Usage: arabizi-ctl disable <input-source-id>\n", stderr)
        exit(2)
    }
    guard let src = findSource(byID: args[1]) else {
        fputs("Input source not found: \(args[1])\n", stderr)
        exit(1)
    }
    let status = TISDisableInputSource(src)
    if status != noErr {
        fputs("TISDisableInputSource failed: \(status)\n", stderr)
        exit(1)
    }
    print("Disabled: \(args[1])")

case "select":
    guard args.count >= 2 else {
        fputs("Usage: arabizi-ctl select <input-source-id>\n", stderr)
        exit(2)
    }
    guard let src = findSource(byID: args[1]) else {
        fputs("Input source not found: \(args[1])\n", stderr)
        exit(1)
    }
    let status = TISSelectInputSource(src)
    if status != noErr {
        fputs("TISSelectInputSource failed: \(status)\n", stderr)
        exit(1)
    }
    print("Selected: \(args[1])")

default:
    print("Usage: arabizi-ctl <list [--all] | current | register <app> | enable <id> | disable <id> | is-enabled <id> | select <id> | refresh>")
}
