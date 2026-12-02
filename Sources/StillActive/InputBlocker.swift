import CoreGraphics
import Foundation
import os

/// Temporarily swallows the user's keyboard/mouse input using an active CGEventTap.
///
/// The tap lives on its own thread so it stays responsive while the main thread is
/// busy switching apps. Releases (key up, mouse up, modifier release) are let through
/// so nothing gets stuck down. Events stamped with `KeySender.marker` always pass.
final class InputBlocker {
    private let log = Logger(subsystem: "io.github.stephenp.StillActive", category: "InputBlocker")
    private var tap: CFMachPort?
    private let lock = NSLock()
    private var blocking = false
    private var generation = 0
    private var swallowed = 0

    private static let blockedTypes: [CGEventType] = [
        .keyDown, .flagsChanged,
        .leftMouseDown, .rightMouseDown, .otherMouseDown,
        .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
        .scrollWheel,
    ]

    /// Modifier key codes → the flag that is set while that key is held.
    private static let modifierFlags: [Int64: CGEventFlags] = [
        56: .maskShift, 60: .maskShift,
        59: .maskControl, 62: .maskControl,
        58: .maskAlternate, 61: .maskAlternate,
        55: .maskCommand, 54: .maskCommand,
        63: .maskSecondaryFn,
    ]

    /// Creates the (disabled) tap. Returns false if Accessibility isn't granted.
    func prepare() -> Bool {
        if tap != nil { return true }
        let mask = Self.blockedTypes.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: blockerCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            log.error("Could not create event tap (Accessibility permission missing?)")
            return false
        }
        CGEvent.tapEnable(tap: tap, enable: false)
        self.tap = tap

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "StillActive.InputBlocker"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return true
    }

    /// Starts blocking. A safety timer always unblocks after `timeout` seconds.
    func block(timeout: TimeInterval) -> Bool {
        guard prepare(), let tap else { return false }
        let gen: Int = lock.withLock {
            blocking = true
            swallowed = 0
            generation += 1
            return generation
        }
        CGEvent.tapEnable(tap: tap, enable: true)
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
            guard let self else { return }
            let stale = self.lock.withLock { self.generation != gen || !self.blocking }
            if !stale {
                self.log.warning("Safety timeout hit; unblocking input")
                self.unblock()
            }
        }
        return true
    }

    /// Stops blocking. Returns how many user events were swallowed.
    @discardableResult
    func unblock() -> Int {
        let count: Int = lock.withLock {
            blocking = false
            return swallowed
        }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        return count
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if lock.withLock({ blocking }), let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if event.getIntegerValueField(.eventSourceUserData) == KeySender.marker {
            return Unmanaged.passUnretained(event)
        }
        let shouldBlock: Bool = lock.withLock { blocking }
        guard shouldBlock else { return Unmanaged.passUnretained(event) }

        if type == .flagsChanged {
            // Let modifier releases through; swallow presses (e.g. Cmd → Windows key).
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            guard let flag = Self.modifierFlags[code], event.flags.contains(flag) else {
                return Unmanaged.passUnretained(event)
            }
        }
        lock.withLock { swallowed += 1 }
        return nil
    }
}

private func blockerCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let blocker = Unmanaged<InputBlocker>.fromOpaque(refcon).takeUnretainedValue()
    return blocker.handle(type: type, event: event)
}
