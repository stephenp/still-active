import CoreGraphics
import Foundation

struct KeyStroke {
    let keyCode: CGKeyCode
    /// Non-nil for modifier keys: these are sent as flagsChanged events.
    let modifier: CGEventFlags?
}

/// Builds and posts synthetic keyboard events.
enum KeySender {
    /// Stamped into every event we create so our own InputBlocker lets it through.
    static let marker: Int64 = 0x5243_4146 // "RCAF"

    private static let nonCoalesced = CGEventFlags(rawValue: 0x100)

    static func makeEvents(_ stroke: KeyStroke) -> (down: CGEvent, up: CGEvent)? {
        // A private state source keeps the user's held modifiers out of our events.
        let source = CGEventSource(stateID: .privateState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: false)
        else { return nil }

        if let mod = stroke.modifier {
            down.type = .flagsChanged
            up.type = .flagsChanged
            down.flags = mod.union(nonCoalesced)
            up.flags = nonCoalesced
        } else {
            down.flags = nonCoalesced
            up.flags = nonCoalesced
        }
        for e in [down, up] {
            e.setIntegerValueField(.eventSourceUserData, value: marker)
        }
        return (down, up)
    }

    /// Delivers directly to a process's event queue. Focus does not change.
    @discardableResult
    static func postToPid(_ pid: pid_t, _ stroke: KeyStroke) async -> Bool {
        guard let ev = makeEvents(stroke) else { return false }
        ev.down.postToPid(pid)
        try? await Task.sleep(nanoseconds: 20_000_000)
        ev.up.postToPid(pid)
        return true
    }

    /// Injects at the HID level, i.e. to whatever app is frontmost, like a real keyboard.
    @discardableResult
    static func postHID(_ stroke: KeyStroke) async -> Bool {
        guard let ev = makeEvents(stroke) else { return false }
        ev.down.post(tap: .cghidEventTap)
        try? await Task.sleep(nanoseconds: 20_000_000)
        ev.up.post(tap: .cghidEventTap)
        return true
    }
}
