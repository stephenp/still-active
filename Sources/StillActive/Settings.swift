import CoreGraphics
import Foundation

/// The "invisible" keystroke sent to the remote session.
enum KeyChoice: String, CaseIterable {
    case control, shift, option, f15

    var title: String {
        switch self {
        case .shift: return "Shift (may trigger Sticky Keys)"
        case .control: return "Control"
        case .option: return "Option (Alt)"
        case .f15: return "F15 (often dropped by the Mac RDP client)"
        }
    }

    var stroke: KeyStroke {
        switch self {
        // Device-dependent "left key" bits (NX_DEVICEL*KEYMASK) are included so clients
        // that distinguish left/right modifiers see a well-formed event.
        case .shift: return KeyStroke(keyCode: 56, modifier: [.maskShift, CGEventFlags(rawValue: 0x02)])
        case .control: return KeyStroke(keyCode: 59, modifier: [.maskControl, CGEventFlags(rawValue: 0x01)])
        case .option: return KeyStroke(keyCode: 58, modifier: [.maskAlternate, CGEventFlags(rawValue: 0x20)])
        case .f15: return KeyStroke(keyCode: 113, modifier: nil)
        }
    }
}

enum DeliveryMode: String, CaseIterable {
    case background, focusSwap

    var title: String {
        switch self {
        case .background: return "Background (never changes focus)"
        case .focusSwap: return "Focus swap (brief switch, input paused)"
        }
    }
}

/// UserDefaults-backed settings.
final class Settings {
    private let d = UserDefaults.standard

    static let defaultTargets = ["com.microsoft.rdc.macos", "com.microsoft.rdc.macos.beta"]

    init() {
        d.register(defaults: [
            "enabled": true,
            "interval": 60.0,
            "jitter": 0.15,
            "key": KeyChoice.control.rawValue,
            "mode": DeliveryMode.background.rawValue,
        ])
    }

    var enabled: Bool {
        get { d.bool(forKey: "enabled") }
        set { d.set(newValue, forKey: "enabled") }
    }

    /// Seconds between keystrokes (before jitter).
    var interval: TimeInterval {
        get { max(5, d.double(forKey: "interval")) }
        set { d.set(max(5, newValue), forKey: "interval") }
    }

    /// Fraction 0...0.5; each interval is randomized by ± this amount.
    var jitter: Double {
        get { min(0.5, max(0, d.double(forKey: "jitter"))) }
        set { d.set(newValue, forKey: "jitter") }
    }

    var key: KeyChoice {
        get { KeyChoice(rawValue: d.string(forKey: "key") ?? "") ?? .control }
        set { d.set(newValue.rawValue, forKey: "key") }
    }

    var mode: DeliveryMode {
        get { DeliveryMode(rawValue: d.string(forKey: "mode") ?? "") ?? .background }
        set { d.set(newValue.rawValue, forKey: "mode") }
    }

    /// The app picked in the Target menu; nil means the default (Windows App).
    /// Can also be set with:
    ///   defaults write io.github.stephenp.StillActive targetBundleID com.example.App
    var customTargetBundleID: String? {
        get { d.string(forKey: "targetBundleID").flatMap { $0.isEmpty ? nil : $0 } }
        set { d.set(newValue, forKey: "targetBundleID") }
    }

    /// Display name remembered for the custom target, so the menu can name it while it isn't running.
    var customTargetName: String? {
        get { d.string(forKey: "targetName").flatMap { $0.isEmpty ? nil : $0 } }
        set { d.set(newValue, forKey: "targetName") }
    }

    var target: TargetApp {
        guard let id = customTargetBundleID else {
            return TargetApp(bundleIDs: Self.defaultTargets, name: "Windows App")
        }
        return TargetApp(bundleIDs: [id], name: customTargetName ?? TargetApp.displayName(forBundleID: id))
    }
}
