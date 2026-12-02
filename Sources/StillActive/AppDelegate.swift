import AppKit
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    enum Outcome {
        case sent(method: String)
        case skipped(reason: String)
        case failed(reason: String)
    }

    let settings = Settings()
    let swapper = FocusSwapper()
    private let log = Logger(subsystem: "io.github.stephenp.StillActive", category: "Engine")
    private var menu: MenuController!
    private var timer: Timer?
    private var busy = false

    private(set) var nextFire: Date?
    private(set) var lastOutcome: Outcome?
    private(set) var lastDate: Date?

    var target: TargetApp { settings.target }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu = MenuController(app: self)
        if !Permissions.accessibilityGranted {
            Permissions.promptForAccessibility()
            watchForAccessibilityGrant()
        }
        reschedule()
    }

    /// Updates the menu bar icon as soon as the user grants Accessibility (no relaunch needed).
    private func watchForAccessibilityGrant() {
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard Permissions.accessibilityGranted else { return }
            t.invalidate()
            Task { @MainActor in self?.menu.refresh() }
        }
    }

    // MARK: Scheduling

    func reschedule() {
        timer?.invalidate()
        timer = nil
        nextFire = nil
        guard settings.enabled else { menu.refresh(); return }

        let j = settings.jitter
        let delay = max(5, settings.interval * (1 + Double.random(in: -j...j)))
        let fire = Date().addingTimeInterval(delay)
        nextFire = fire
        let t = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                await self.nudge(stroke: self.settings.key.stroke, label: self.settings.key.title)
                self.reschedule()
            }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        menu.refresh()
    }

    // MARK: Sending

    /// Sends one keystroke using the configured delivery mode.
    @discardableResult
    func nudge(stroke: KeyStroke, label: String) async -> Outcome {
        let outcome = await performNudge(stroke: stroke)
        lastOutcome = outcome
        lastDate = Date()
        switch outcome {
        case .sent(let m): log.info("Sent \(label, privacy: .public) via \(m, privacy: .public)")
        case .skipped(let r): log.info("Skipped: \(r, privacy: .public)")
        case .failed(let r): log.error("Failed: \(r, privacy: .public)")
        }
        menu.refresh()
        return outcome
    }

    private func performNudge(stroke: KeyStroke) async -> Outcome {
        guard Permissions.accessibilityGranted else {
            return .failed(reason: "Accessibility permission not granted")
        }
        let target = self.target
        guard let app = target.running else {
            return .skipped(reason: "\(target.name) isn't running")
        }
        guard !busy else { return .skipped(reason: "Previous send still in progress") }
        busy = true
        defer { busy = false }

        if app.isActive {
            // You're already in the target app. If you've used the keyboard/mouse recently the
            // remote session is active anyway, so there's nothing to do.
            if Permissions.hardwareIdleSeconds < settings.interval {
                return .skipped(reason: "You're using \(target.name)")
            }
            // It's frontmost, so a plain HID keystroke reaches it without any focus change.
            await KeySender.postHID(stroke)
            return .sent(method: "direct (\(target.name) focused)")
        }

        switch settings.mode {
        case .background:
            await KeySender.postToPid(app.processIdentifier, stroke)
            return .sent(method: "background")

        case .focusSwap:
            let r = await swapper.perform(target: app, stroke: stroke)
            return r.success ? .sent(method: "focus swap, \(r.milliseconds) ms") : .failed(reason: r.detail)
        }
    }

    // MARK: Actions from the menu

    func setEnabled(_ on: Bool) { settings.enabled = on; reschedule() }
    func setInterval(_ s: TimeInterval) { settings.interval = s; reschedule() }
    func setJitter(_ j: Double) { settings.jitter = j; reschedule() }
    func setKey(_ k: KeyChoice) { settings.key = k; menu.refresh() }

    /// Pass nil to go back to the default target (Windows App).
    func setTarget(_ app: NSRunningApplication?) {
        settings.customTargetBundleID = app?.bundleIdentifier
        settings.customTargetName = app?.localizedName
        lastOutcome = nil
        lastDate = nil
        menu.refresh()
    }

    func setMode(_ m: DeliveryMode) {
        settings.mode = m
        menu.refresh()
    }
}
