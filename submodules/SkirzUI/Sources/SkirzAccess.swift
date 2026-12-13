import UIKit

/// No gate. SkirzGram is the free build; this type exists so the menu and the
/// integration points have one honest place to ask, and so a future paid layer
/// could be dropped in without touching call sites.
public enum SkirzAccess {

    public static var isUnlocked: Bool { true }

    /// Kept for parity with the menu copy that says "free build".
    public static let badgeText = "FREE"
}

/// Counts taps on a tab bar item and reports when three land inside the window.
/// Used to open the decoration sheet without shipping a visible button.
public final class SkirzTapCounter {

    public static let shared = SkirzTapCounter()

    /// 1.2 s between taps: long enough for a thumb, short enough that stray
    /// taps while switching tabs never add up.
    public var window: TimeInterval = 1.2
    public var required: Int = 3

    private let lock = NSLock()
    private var timestamps: [TimeInterval] = []
    private var tag: String?

    /// `tag` identifies the control that was tapped. A run only counts when
    /// every tap in it carries the same tag, so switching between tabs quickly
    /// never opens the sheet by accident.
    public func registerTap(_ tag: String = "") -> Bool {
        let now = Date().timeIntervalSince1970
        lock.lock()
        defer { lock.unlock() }

        if self.tag != tag {
            self.tag = tag
            timestamps.removeAll()
        }

        timestamps.append(now)
        timestamps.removeAll { now - $0 > window }

        if timestamps.count >= required {
            timestamps.removeAll()
            self.tag = nil
            return true
        }
        return false
    }

    public func reset() {
        lock.lock()
        timestamps.removeAll()
        tag = nil
        lock.unlock()
    }
}

// MARK: - color helpers

public enum SkirzColor {

    /// `#RRGGBB`, `#RGB`, with or without the hash. Returns nil on anything else
    /// so a typo in the menu cannot paint black over a working theme.
    public static func parse(_ hex: String) -> UIColor? {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if text.hasPrefix("#") { text.removeFirst() }
        if text.count == 3 {
            text = text.map { String($0) + String($0) }.joined()
        }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        return UIColor(red: CGFloat((value >> 16) & 0xFF) / 255.0,
                       green: CGFloat((value >> 8) & 0xFF) / 255.0,
                       blue: CGFloat(value & 0xFF) / 255.0,
                       alpha: 1.0)
    }

    public static func hex(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return "#000000" }
        return String(format: "#%02X%02X%02X",
                      Int((r * 255).rounded()),
                      Int((g * 255).rounded()),
                      Int((b * 255).rounded()))
    }

    public static func gradient(top: String, bottom: String, in bounds: CGRect) -> CAGradientLayer {
        let layer = CAGradientLayer()
        layer.frame = bounds
        layer.colors = [
            (parse(top) ?? .clear).cgColor,
            (parse(bottom) ?? .clear).cgColor,
        ]
        layer.startPoint = CGPoint(x: 0.5, y: 0)
        layer.endPoint = CGPoint(x: 0.5, y: 1)
        return layer
    }
}
