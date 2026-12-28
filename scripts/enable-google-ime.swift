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

// The modes report themselves as enabled even when the input method is off, so check both
func googleIsEnabled() -> Bool {
    return ([googleBundle] + googleModes).allSatisfy { id in
        sources().contains { text($0, kTISPropertyInputSourceID) == id && isEnabled($0) }
    }
}

// macOS asks the user about every request, even for a source that is already on. So ask only
// when needed, one source at a time, and wait for the answer. The input method comes before its modes.
if !googleIsEnabled() {
    TISRegisterInputSource(app as CFURL)
    print("Allow Google Japanese Input in the dialog of macOS (waiting up to 60 seconds)")
    for id in [googleBundle] + googleModes {
        guard let source = sources().first(where: { text($0, kTISPropertyInputSourceID) == id }),
            !isEnabled(source)
        else { continue }
        TISEnableInputSource(source)
        let deadline = Date().addingTimeInterval(60)
        while !googleIsEnabled() && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
    }
}

// Keep the built-in input until Google is really on; otherwise no Japanese input would be left
guard googleIsEnabled() else {
    print("ACTION NEEDED: add Google Japanese Input (Hiragana) in System Settings > Keyboard > Input Sources, then rerun scripts/setup-macos.sh to turn off the built-in Japanese input.")
    exit(1)
}
for source in sources()
where text(source, kTISPropertyBundleID).hasPrefix(builtinBundlePrefix) && isEnabled(source) {
    TISDisableInputSource(source)
}
print("OK: Google Japanese Input is enabled")
