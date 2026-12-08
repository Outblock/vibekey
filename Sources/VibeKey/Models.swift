import Foundation
import CoreGraphics

/// One physical control on one HID device, e.g. the DJI receiver's button.
struct ButtonSource: Codable, Hashable {
    var vendorID: Int
    var productID: Int
    var usagePage: Int
    var usage: Int
    var deviceName: String

    func matches(_ other: ButtonSource) -> Bool {
        vendorID == other.vendorID && productID == other.productID
            && usagePage == other.usagePage && usage == other.usage
    }

    var buttonName: String {
        if usagePage == 0x0C, let name = consumerUsageNames[usage] { return name }
        if usagePage == 0x07, let name = hidKeyName(usage) { return name }
        if usagePage == 0x09 { return "Mouse \(usage)" }
        return String(format: "0x%02X:0x%02X", usagePage, usage)
    }
}

/// A keyboard shortcut to synthesize. `keyCode` may itself be a modifier key
/// (e.g. Right Option) for modifier-only shortcuts used by push-to-talk dictation apps.
struct Shortcut: Codable, Hashable {
    var keyCode: UInt16
    var modifiers: UInt64   // CGEventFlags raw value, device-independent bits only

    var flags: CGEventFlags { CGEventFlags(rawValue: modifiers) }
    var isModifierOnly: Bool { modifierKeyFlag[keyCode] != nil }

    var display: String {
        var s = ""
        if flags.contains(.maskSecondaryFn) && keyCode != 63 { s += "fn " }
        if flags.contains(.maskControl) && !isModifierOnly { s += "⌃" }
        if flags.contains(.maskAlternate) && !isModifierOnly { s += "⌥" }
        if flags.contains(.maskShift) && !isModifierOnly { s += "⇧" }
        if flags.contains(.maskCommand) && !isModifierOnly { s += "⌘" }
        return s + keyName(keyCode)
    }
}

extension Shortcut {
    /// The shortcut split into keycaps: modifiers first, then the key.
    var keycaps: [(label: String, sub: String?)] {
        var caps: [(String, String?)] = []
        if !isModifierOnly {
            if flags.contains(.maskSecondaryFn) { caps.append(("fn", nil)) }
            if flags.contains(.maskControl) { caps.append(("⌃", nil)) }
            if flags.contains(.maskAlternate) { caps.append(("⌥", nil)) }
            if flags.contains(.maskShift) { caps.append(("⇧", nil)) }
            if flags.contains(.maskCommand) { caps.append(("⌘", nil)) }
            caps.append((keyName(keyCode), nil))
            return caps
        }
        let side: [UInt16: (String, String?)] = [
            54: ("⌘", "right"), 55: ("⌘", "left"), 56: ("⇧", "left"), 60: ("⇧", "right"),
            58: ("⌥", "left"), 61: ("⌥", "right"), 59: ("⌃", "left"), 62: ("⌃", "right"), 63: ("fn", nil),
        ]
        if flags.contains(.maskControl) { caps.append(("⌃", nil)) }
        if flags.contains(.maskAlternate) { caps.append(("⌥", nil)) }
        if flags.contains(.maskShift) { caps.append(("⇧", nil)) }
        if flags.contains(.maskCommand) { caps.append(("⌘", nil)) }
        caps.append(side[keyCode] ?? (keyName(keyCode), nil))
        return caps
    }
}

enum TriggerMode: String, Codable, CaseIterable {
    case tap        // single press → tap shortcut once
    case doubleTap  // two presses within 0.3 s
    case longPress  // held for 0.5 s
    case hold       // shortcut held down for as long as the button is held (push-to-talk)
    case toggle     // first press holds the shortcut down, next press releases it

    var label: String {
        switch self {
        case .tap: "Tap"
        case .doubleTap: "Double"
        case .longPress: "Long"
        case .hold: "Hold"
        case .toggle: "Toggle"
        }
    }
}

struct Mapping: Codable, Identifiable, Hashable {
    var id = UUID()
    var source: ButtonSource
    var shortcut: Shortcut?
    var mode: TriggerMode = .tap
    var enabled = true
}

let consumerUsageNames: [Int: String] = [
    0x30: "Power", 0xB0: "Play", 0xB1: "Pause", 0xB5: "Next Track", 0xB6: "Previous Track",
    0xB7: "Stop", 0xCD: "Play/Pause", 0xE2: "Mute", 0xE9: "Volume +", 0xEA: "Volume −",
    0x221: "Search", 0x223: "Home", 0x224: "Back",
]

/// Modifier keys and the flag each one sets.
let modifierKeyFlag: [UInt16: CGEventFlags] = [
    54: .maskCommand, 55: .maskCommand,
    56: .maskShift, 60: .maskShift,
    58: .maskAlternate, 61: .maskAlternate,
    59: .maskControl, 62: .maskControl,
    63: .maskSecondaryFn,
]

func keyName(_ code: UInt16) -> String {
    let names: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
        20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8",
        29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩", 37: "L",
        38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M",
        47: ".", 48: "⇥", 49: "Space", 50: "`", 51: "⌫", 53: "⎋",
        54: "Right ⌘", 55: "Left ⌘", 56: "Left ⇧", 57: "⇪", 58: "Left ⌥", 59: "Left ⌃",
        60: "Right ⇧", 61: "Right ⌥", 62: "Right ⌃", 63: "fn",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11",
        105: "F13", 106: "F16", 107: "F14", 109: "F10", 111: "F12", 113: "F15",
        114: "Help", 115: "Home", 116: "PgUp", 117: "⌦", 118: "F4", 119: "End",
        120: "F2", 121: "PgDn", 122: "F1", 123: "←", 124: "→", 125: "↓", 126: "↑",
        64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
    return names[code] ?? "Key \(code)"
}

/// Names for HID Keyboard page (0x07) usages.
func hidKeyName(_ u: Int) -> String? {
    switch u {
    case 0x04...0x1D: return String(UnicodeScalar(UInt8(0x41 + u - 0x04)))
    case 0x1E...0x26: return String(u - 0x1D)
    case 0x27: return "0"
    case 0x3A...0x45: return "F\(u - 0x39)"
    case 0x68...0x73: return "F\(u - 0x68 + 13)"
    default: break
    }
    let names: [Int: String] = [
        0x28: "Return", 0x29: "Esc", 0x2A: "Delete", 0x2B: "Tab", 0x2C: "Space", 0x2D: "-", 0x2E: "=",
        0x2F: "[", 0x30: "]", 0x31: "\\", 0x33: ";", 0x34: "'", 0x35: "`", 0x36: ",", 0x37: ".", 0x38: "/",
        0x49: "Insert", 0x4A: "Home", 0x4B: "Page Up", 0x4C: "Forward Delete", 0x4D: "End", 0x4E: "Page Down",
        0x4F: "→", 0x50: "←", 0x51: "↓", 0x52: "↑", 0x65: "Menu",
        0xE0: "Left ⌃", 0xE1: "Left ⇧", 0xE2: "Left ⌥", 0xE3: "Left ⌘",
        0xE4: "Right ⌃", 0xE5: "Right ⇧", 0xE6: "Right ⌥", 0xE7: "Right ⌘",
    ]
    return names[u]
}
