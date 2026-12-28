// Try to enable Google Japanese Input. Once it is on, turn off the built-in Japanese
// input so that the kana key always selects Google. Exits 0 without changes when Google is not installed.
import Carbon
import Foundation

let googleModes = ["com.google.inputmethod.Japanese.base"]
let googleBundle = "com.google.inputmethod.Japanese"
let builtinBundlePrefix = "com.apple.inputmethod.Kotoeri"

func text(_ source: TISInputSource, _ key: CFString) -> String {
    guard let value = TISGetInputSourceProperty(source, key) else { return "" }
    return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
}

func isEnabled(_ source: TISInputSource) -> Bool {
    guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled) else { return false }
    return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(value).takeUnretainedValue())
}

func sources() -> [TISInputSource] {
    return (TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource]) ?? []
}

let app = URL(fileURLWithPath: "/Library/Input Methods/GoogleJapaneseInput.app")
guard FileManager.default.fileExists(atPath: app.path) else {
    print("skip: Google Japanese Input is not installed")
    exit(0)
}
TISRegisterInputSource(app as CFURL)

// The input method itself has to be enabled before its modes
let wanted = [googleBundle] + googleModes
for id in wanted {
    if let source = sources().first(where: { text($0, kTISPropertyInputSourceID) == id }) {
        TISEnableInputSource(source)
    }
}
RunLoop.current.run(until: Date().addingTimeInterval(2))

// macOS may ignore the request and still return success. The modes report themselves as
// enabled even then, so trust only the input method, and keep the built-in input until it is on.
let enabled = wanted.allSatisfy { id in
    sources().contains { text($0, kTISPropertyInputSourceID) == id && isEnabled($0) }
}
guard enabled else {
    print("ACTION NEEDED: add Google Japanese Input (Hiragana) in System Settings > Keyboard > Input Sources, then rerun scripts/setup-macos.sh to turn off the built-in Japanese input.")
    exit(1)
}
for source in sources()
where text(source, kTISPropertyBundleID).hasPrefix(builtinBundlePrefix) && isEnabled(source) {
    TISDisableInputSource(source)
}
print("OK: Google Japanese Input is enabled")
