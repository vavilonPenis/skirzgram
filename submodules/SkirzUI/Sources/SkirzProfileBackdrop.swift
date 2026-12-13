import UIKit

/// Profile header background. Sits behind the avatar and name rows, and is
/// intentionally a plain gradient layer rather than an image so it costs one
/// draw call and never needs a cache.
public final class SkirzProfileBackdrop: UIView {

    private let gradient = CAGradientLayer()
    private let veil = UIView()

    public var theme: SkirzTheme {
        didSet { apply() }
    }

    public init(frame: CGRect, theme: SkirzTheme) {
        self.theme = theme
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.addSublayer(gradient)
        veil.backgroundColor = .black
        veil.isUserInteractionEnabled = false
        addSubview(veil)
        apply()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    public override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
        veil.frame = bounds
    }

    private func apply() {
        gradient.colors = [
            (SkirzColor.parse(theme.topHex) ?? .clear).cgColor,
            (SkirzColor.parse(theme.bottomHex) ?? .clear).cgColor,
        ]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        gradient.frame = bounds
        veil.alpha = min(1, max(0, theme.overlayAlpha))
    }
}

/// Convenience: build the text colour a decorated header should use.
public extension SkirzTheme {
    var textColor: UIColor { SkirzColor.parse(textHex) ?? .label }
}
