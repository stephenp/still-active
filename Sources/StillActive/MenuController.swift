import AppKit

/// NSMenuItem that runs a closure.
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("unused") }

    @objc private func fire() { handler() }
}

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private unowned let app: AppDelegate
    private var s: Settings { app.settings }

    /// The "Next: in …" line, updated live while the menu is open.
    private var nextItem: NSMenuItem?
    private var menuOpen = false
    private var ticker: Timer?
    private let headsUp = HeadsUpPopover()
    /// The send the user dismissed the heads-up for, so it stays hidden until the next one.
    private var dismissedFire: Date?

    /// Focus-swap countdown appears next to the icon from this many seconds out.
    private static let countdownFrom: TimeInterval = 59
    /// The heads-up bubble appears from this many seconds out.
    private static let headsUpFrom: TimeInterval = 10

    private static let intervals: [TimeInterval] = [30, 60, 120, 180, 240]
    private static let jitters: [Double] = [0, 0.10, 0.15, 0.25]

    init(app: AppDelegate) {
        self.app = app
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        headsUp.onClick = { [unowned self] in
            dismissedFire = app.nextFire
            headsUp.hide()
        }
        refresh()

        // .common includes the event-tracking mode a menu runs in, so this also fires while it's open.
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    func refresh() {
        // Heartbeat line; dimmed while paused, warning triangle until Accessibility is granted.
        let trusted = Permissions.accessibilityGranted
        let symbol = trusted ? "waveform.path.ecg" : "exclamationmark.triangle"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Still Active")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.appearsDisabled = trusted && !s.enabled
        statusItem.button?.toolTip = "Still Active — " + (s.enabled ? "running" : "paused")
    }

    // Rebuilt each time it opens so status lines are current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        refresh()

        let trusted = Permissions.accessibilityGranted
        let target = app.target

        info(menu, s.enabled ? "Still Active — Running" : "Still Active — Paused", bold: true)
        if let last = app.lastOutcome, let date = app.lastDate {
            let time = Self.timeFormatter.string(from: date)
            switch last {
            case .sent(let m): info(menu, "Last: sent at \(time) (\(m))")
            case .skipped(let r): info(menu, "Last: skipped at \(time) — \(r)")
            case .failed(let r): info(menu, "Last: failed at \(time) — \(r)")
            }
        }
        nextItem = nil
        if let title = nextTitle() {
            info(menu, title)
            nextItem = menu.items.last
        }

        if !trusted {
            menu.addItem(.separator())
            menu.addItem(ActionItem("⚠︎ Grant Accessibility Permission…") {
                Permissions.promptForAccessibility()
                Permissions.openAccessibilitySettings()
            })
        }

        menu.addItem(.separator())
        menu.addItem(ActionItem("Enabled", checked: s.enabled) { [unowned self] in app.setEnabled(!s.enabled) })

        menu.addItem(.separator())
        menu.addItem(submenu("Target: \(target.name)") { sub in buildTargetMenu(sub, current: target) })
        menu.addItem(submenu("Interval: \(Self.format(s.interval))") { sub in
            for i in Self.intervals {
                sub.addItem(ActionItem("Every \(Self.format(i))", checked: s.interval == i) { [unowned self] in app.setInterval(i) })
            }
            let custom = !Self.intervals.contains(s.interval)
            sub.addItem(.separator())
            sub.addItem(ActionItem(custom ? "Custom (\(Self.format(s.interval)))…" : "Custom…", checked: custom) { [unowned self] in
                promptCustomInterval()
            })
        })
        menu.addItem(submenu("Random Jitter: ±\(Int(s.jitter * 100))%") { sub in
            for j in Self.jitters {
                let title = j == 0 ? "None" : "±\(Int(j * 100))%"
                sub.addItem(ActionItem(title, checked: abs(s.jitter - j) < 0.001) { [unowned self] in app.setJitter(j) })
            }
        })
        menu.addItem(submenu("Key: \(s.key.title)") { sub in
            for k in KeyChoice.allCases {
                sub.addItem(ActionItem(k.title, checked: s.key == k) { [unowned self] in app.setKey(k) })
            }
        })
        menu.addItem(submenu("Delivery: \(s.mode == .background ? "Background" : "Focus swap")") { sub in
            for m in DeliveryMode.allCases {
                sub.addItem(ActionItem(m.title, checked: s.mode == m) { [unowned self] in app.setMode(m) })
            }
        })

        menu.addItem(.separator())
        menu.addItem(ActionItem("Launch at Login", checked: LoginItem.isEnabled) {
            do { try LoginItem.set(!LoginItem.isEnabled) } catch {
                Self.showError("Couldn't change the login item", error.localizedDescription)
            }
        })

        menu.addItem(.separator())
        menu.addItem(ActionItem("About Still Active") {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.orderFrontStandardAboutPanel(nil)
        })
        let quit = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    // MARK: Live countdown

    func menuWillOpen(_ menu: NSMenu) {
        menuOpen = true
        headsUp.hide()
    }

    func menuDidClose(_ menu: NSMenu) {
        menuOpen = false
        nextItem = nil
    }

    private func nextTitle() -> String? {
        app.nextFire.map { "Next: in \(Self.format(max(0, $0.timeIntervalSinceNow)))" }
    }

    private func tick() {
        if menuOpen, let item = nextItem {
            item.title = nextTitle() ?? "Next: sending…"
        }

        // Seconds until the next send, but only if that send will switch focus.
        var swapIn: Int?
        if let fire = app.nextFire, s.enabled, s.mode == .focusSwap, Permissions.accessibilityGranted,
           let target = app.target.running, !target.isActive {
            let remaining = fire.timeIntervalSinceNow
            if remaining > 0 && remaining <= Self.countdownFrom { swapIn = Int(remaining.rounded(.up)) }
        }

        guard let button = statusItem.button else { return }
        let title = swapIn.map { " " + String(format: "%02d", $0) } ?? ""
        if button.title != title {
            button.title = title
            button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        }

        if let seconds = swapIn, seconds <= Int(Self.headsUpFrom), !menuOpen, dismissedFire != app.nextFire {
            headsUp.show(
                title: "Switching to \(app.target.name) in " + String(format: "%02ds", seconds),
                body: "Focus will move there for a moment to send a keystroke, then come back. Keyboard and mouse pause briefly. Click to dismiss.",
                below: button
            )
        } else if headsUp.isVisible {
            headsUp.hide()
        }
    }

    private func buildTargetMenu(_ sub: NSMenu, current: TargetApp) {
        let defaultItem = ActionItem("Windows App (default)", checked: current.isDefault) { [unowned self] in app.setTarget(nil) }
        defaultItem.image = Self.icon(for: TargetApp(bundleIDs: Settings.defaultTargets, name: "").running)
        sub.addItem(defaultItem)
        sub.addItem(.separator())

        let header = NSMenuItem(title: "Running Apps", action: nil, keyEquivalent: "")
        header.isEnabled = false
        sub.addItem(header)

        let currentIDs = current.isDefault ? [] : current.bundleIDs
        var listedCurrent = false
        for runningApp in TargetApp.pickable {
            guard let id = runningApp.bundleIdentifier, !Settings.defaultTargets.contains(id) else { continue }
            let checked = currentIDs.contains(id)
            listedCurrent = listedCurrent || checked
            let item = ActionItem(runningApp.localizedName ?? id, checked: checked) { [unowned self] in app.setTarget(runningApp) }
            item.image = Self.icon(for: runningApp)
            item.toolTip = id
            sub.addItem(item)
        }
        // Keep a selected app visible (and checked) even after it quits.
        if !current.isDefault && !listedCurrent {
            sub.addItem(.separator())
            let item = NSMenuItem(title: "\(current.name) (not running)", action: nil, keyEquivalent: "")
            item.state = .on
            item.isEnabled = false
            sub.addItem(item)
        }
    }

    private static func icon(for app: NSRunningApplication?) -> NSImage? {
        guard let image = app?.icon?.copy() as? NSImage else { return nil }
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    // MARK: Helpers

    private func info(_ menu: NSMenu, _ text: String, bold: Bool = false) {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        if bold {
            item.attributedTitle = NSAttributedString(string: text, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
        }
        menu.addItem(item)
    }

    private func submenu(_ title: String, build: (NSMenu) -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false
        build(sub)
        item.submenu = sub
        return item
    }

    private func promptCustomInterval() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Custom Interval"
        alert.informativeText = "Seconds between keystrokes (minimum 5). Teams usually goes Away after 5 minutes of inactivity."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.stringValue = String(Int(s.interval))
        alert.accessoryView = field
        alert.addButton(withTitle: "Set")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn, let v = Double(field.stringValue.trimmingCharacters(in: .whitespaces)), v >= 5 {
            app.setInterval(v)
        }
    }

    private static func showError(_ title: String, _ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return "\(s)s" }
        let m = s / 60, r = s % 60
        return r == 0 ? "\(m)m" : "\(m)m \(r)s"
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .medium
        f.dateStyle = .none
        return f
    }()
}
