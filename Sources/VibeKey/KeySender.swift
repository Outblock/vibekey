import AppKit
import CoreGraphics
import ApplicationServices

/// Synthesizes keyboard and media-key events. Needs the Accessibility permission.
enum KeySender {
    private static let source = CGEventSource(stateID: .hidSystemState)

    static func tap(_ s: Shortcut) {
        down(s)
        // A real key press lasts tens of ms; some input methods ignore a zero-length tap.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { up(s) }
    }

    static func down(_ s: Shortcut) {
        if s.isModifierOnly {
            postFlagsChanged(s.keyCode, flags: s.flags.union(modifierKeyFlag[s.keyCode]!))
        } else {
            post(s.keyCode, down: true, flags: s.flags)
        }
    }

    static func up(_ s: Shortcut) {
        if s.isModifierOnly {
            postFlagsChanged(s.keyCode, flags: s.flags.subtracting(modifierKeyFlag[s.keyCode]!))
        } else {
            post(s.keyCode, down: false, flags: s.flags)
        }
    }

    private static func post(_ code: UInt16, down: Bool, flags: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        e.flags = flags
        e.post(tap: .cghidEventTap)
        Log.write("post key=\(code) down=\(down) ax=\(AXIsProcessTrusted())")
    }

    /// Device-dependent bits (NX_DEVICE*KEYMASK) a real keyboard sets per physical key.
    /// Apps that tell Right ⌥ from Left ⌥ (e.g. WeChat IME) look at these.
    private static let deviceBit: [UInt16: UInt64] = [
        59: 0x01, 56: 0x02, 60: 0x04, 55: 0x08, 54: 0x10, 58: 0x20, 61: 0x40, 62: 0x2000,
    ]

    private static func postFlagsChanged(_ code: UInt16, flags: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true) else { return }
        e.type = .flagsChanged
        var raw = flags.rawValue | 0x100   // NX_NONCOALESCEDMASK
        if let bit = deviceBit[code], flags.contains(modifierKeyFlag[code]!) { raw |= bit }
        e.flags = CGEventFlags(rawValue: raw)
        e.post(tap: .cghidEventTap)
        Log.write("post flagsChanged key=\(code) flags=0x\(String(raw, radix: 16)) ax=\(AXIsProcessTrusted())")
    }

    /// Re-emit a consumer-page button that a seized device produced but that has no
    /// mapping, so e.g. the receiver's volume keys keep working.
    static func passthroughConsumer(usage: Int, pressed: Bool) {
        let nxKey: Int32? = [
            0xE9: 0,  // NX_KEYTYPE_SOUND_UP
            0xEA: 1,  // NX_KEYTYPE_SOUND_DOWN
            0xE2: 7,  // NX_KEYTYPE_MUTE
            0xCD: 16, // NX_KEYTYPE_PLAY
            0xB0: 16, 0xB1: 16,
            0xB5: 17, // NX_KEYTYPE_NEXT
            0xB6: 18, // NX_KEYTYPE_PREVIOUS
        ][usage]
        guard let nxKey else { return }
        let data1 = Int((nxKey << 16) | ((pressed ? 0xA : 0xB) << 8))
        let ev = NSEvent.otherEvent(
            with: .systemDefined, location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: pressed ? 0xA00 : 0xB00),
            timestamp: 0, windowNumber: 0, context: nil,
            subtype: 8, data1: data1, data2: -1)
        ev?.cgEvent?.post(tap: .cghidEventTap)
    }
}
