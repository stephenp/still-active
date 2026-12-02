import AppKit
import ApplicationServices

/// Fallback delivery: pause user input, bring the target app forward, send the key at
/// the HID level, return focus to the previous app, and resume input.
@MainActor
final class FocusSwapper {
    struct Result {
        let success: Bool
        let milliseconds: Int
        let swallowedInputs: Int
        let detail: String
    }

    let blocker = InputBlocker()

    func perform(target: NSRunningApplication, stroke: KeyStroke) async -> Result {
        let start = Date()
        let previous = NSWorkspace.shared.frontmostApplication
        let wasHidden = target.isHidden

        guard blocker.block(timeout: 1.5) else {
            return Result(success: false, milliseconds: 0, swallowedInputs: 0,
                          detail: "Couldn't pause input (Accessibility permission?)")
        }

        Self.bringToFront(target, unhide: wasHidden)
        let fronted = await waitUntil(timeout: 0.5) { target.isActive }

        var sent = false
        if fronted {
            // Give the session window a moment to become key before typing.
            try? await Task.sleep(nanoseconds: 40_000_000)
            sent = await KeySender.postHID(stroke)
            // Let the event be routed to the target before focus moves away.
            try? await Task.sleep(nanoseconds: 40_000_000)
        }

        if wasHidden { target.hide() }
        if let previous, previous.processIdentifier != target.processIdentifier {
            Self.bringToFront(previous, unhide: false)
            _ = await waitUntil(timeout: 0.5) { previous.isActive }
        }

        let swallowed = blocker.unblock()
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        let detail = fronted ? (sent ? "ok" : "Failed to create key events")
                             : "\(target.localizedName ?? "The target app") didn't come to the front in time"
        return Result(success: fronted && sent, milliseconds: ms, swallowedInputs: swallowed, detail: detail)
    }

    /// Activates another app. With cooperative activation (macOS 14+), a background app's
    /// activate() can be ignored, so the Accessibility "frontmost" attribute is used as well.
    static func bringToFront(_ app: NSRunningApplication, unhide: Bool) {
        if unhide { app.unhide() }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        app.activate(options: [])
    }

    private func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return condition()
    }
}
