import ObjectiveC
import UIKit

/// Gift card backing: gradient plus stickers.
///
/// Gesture model, same as the paid clients:
///   one finger on a sticker  -> move it
///   two fingers on a sticker -> scale and rotate it
///   one finger on the card   -> nudge the whole layout
///
/// Every gesture writes back through `onEdit`, so the owner persists geometry
/// once per gesture rather than sixty times a second.
public final class SkirzCardView: UIView {

    public var theme: SkirzCardTheme {
        didSet { applyTheme() }
    }

    public var onEdit: ((SkirzCardTheme) -> Void)?

    private let gradient = CAGradientLayer()
    private var stickers: [UUID: UILabel] = [:]
    private var active: UUID?
    private var panStart: CGPoint = .zero
    private var gestureStart: (scale: Double, rotation: Double) = (1, 0)

    public init(frame: CGRect, theme: SkirzCardTheme) {
        self.theme = theme
        super.init(frame: frame)
        clipsToBounds = true
        layer.addSublayer(gradient)
        installCardGestures()
        applyTheme()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    public override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
        for (id, view) in stickers {
            guard let sticker = theme.stickers.first(where: { $0.id == id }) else { continue }
            view.center = CGPoint(x: sticker.x * bounds.width, y: sticker.y * bounds.height)
        }
    }

    // MARK: - rendering

    private func applyTheme() {
        gradient.colors = [
            (SkirzColor.parse(theme.topHex) ?? .clear).cgColor,
            (SkirzColor.parse(theme.bottomHex) ?? .clear).cgColor,
        ]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        gradient.frame = bounds

        let live = Set(theme.stickers.map(\.id))
        for (id, view) in stickers where !live.contains(id) {
            view.removeFromSuperview()
            stickers.removeValue(forKey: id)
        }

        for sticker in theme.stickers {
            let view: UILabel
            if let existing = stickers[sticker.id] {
                view = existing
            } else {
                view = UILabel()
                view.text = sticker.asset
                view.font = .systemFont(ofSize: 44)
                view.sizeToFit()
                view.isUserInteractionEnabled = true
                attach(stickerGestures: view, id: sticker.id)
                addSubview(view)
                stickers[sticker.id] = view
            }
            guard bounds.width > 0 else { continue }
            view.center = CGPoint(x: sticker.x * bounds.width, y: sticker.y * bounds.height)
            view.transform = CGAffineTransform(scaleX: sticker.scale, y: sticker.scale)
                .rotated(by: sticker.rotation)
        }
    }

    // MARK: - gestures

    private func installCardGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(cardPan(_:)))
        pan.delegate = self
        addGestureRecognizer(pan)
    }

    private func attach(stickerGestures view: UIView, id: UUID) {
        objc_setAssociatedObject(view, &SkirzKey.sticker, id, .OBJC_ASSOCIATION_RETAIN)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(stickerPan(_:)))
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(stickerPinch(_:)))
        let rotate = UIRotationGestureRecognizer(target: self, action: #selector(stickerRotate(_:)))
        pinch.delegate = self
        rotate.delegate = self
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(pinch)
        view.addGestureRecognizer(rotate)
    }

    @objc private func stickerPan(_ gesture: UIPanGestureRecognizer) {
        guard let view = gesture.view else { return }
        switch gesture.state {
        case .began:
            active = objc_getAssociatedObject(view, &SkirzKey.sticker) as? UUID
            panStart = view.center
            bringSubviewToFront(view)
        case .changed:
            let delta = gesture.translation(in: self)
            view.center = CGPoint(x: panStart.x + delta.x, y: panStart.y + delta.y)
        case .ended, .cancelled:
            commit(active)
        default:
            break
        }
    }

    @objc private func stickerPinch(_ gesture: UIPinchGestureRecognizer) {
        guard let view = gesture.view,
              let id = objc_getAssociatedObject(view, &SkirzKey.sticker) as? UUID,
              let sticker = theme.stickers.first(where: { $0.id == id }) else { return }

        if gesture.state == .began {
            active = id
            gestureStart = (sticker.scale, sticker.rotation)
        }
        let scale = min(2.5, max(0.4, gestureStart.scale * Double(gesture.scale)))
        view.transform = CGAffineTransform(scaleX: scale, y: scale).rotated(by: gestureStart.rotation)
        if gesture.state == .ended || gesture.state == .cancelled {
            update(id) { $0.scale = scale }
            commit(id)
        }
    }

    @objc private func stickerRotate(_ gesture: UIRotationGestureRecognizer) {
        guard let view = gesture.view,
              let id = objc_getAssociatedObject(view, &SkirzKey.sticker) as? UUID,
              let sticker = theme.stickers.first(where: { $0.id == id }) else { return }

        if gesture.state == .began {
            active = id
            gestureStart = (sticker.scale, sticker.rotation)
        }
        let rotation = gestureStart.rotation + Double(gesture.rotation)
        view.transform = CGAffineTransform(scaleX: gestureStart.scale, y: gestureStart.scale)
            .rotated(by: rotation)
        if gesture.state == .ended || gesture.state == .cancelled {
            update(id) { $0.rotation = rotation }
            commit(id)
        }
    }

    @objc private func cardPan(_ gesture: UIPanGestureRecognizer) {
        // Nudge the whole layout. Divided by ten so a full-width drag is a
        // gentle shift, not a jump.
        let delta = gesture.translation(in: self)
        guard delta != .zero, bounds.width > 0, bounds.height > 0 else { return }
        for view in stickers.values {
            view.center = CGPoint(x: view.center.x + delta.x / 10,
                                  y: view.center.y + delta.y / 10)
        }
        gesture.setTranslation(.zero, in: self)
        if gesture.state == .ended { commitAll() }
    }

    // MARK: - persistence

    private func update(_ id: UUID, _ block: (inout SkirzSticker) -> Void) {
        guard let index = theme.stickers.firstIndex(where: { $0.id == id }) else { return }
        block(&theme.stickers[index])
    }

    private func commit(_ id: UUID?) {
        guard let id, let view = stickers[id],
              bounds.width > 0, bounds.height > 0 else { return }
        update(id) { sticker in
            sticker.x = min(1, max(0, Double(view.center.x / self.bounds.width)))
            sticker.y = min(1, max(0, Double(view.center.y / self.bounds.height)))
        }
        onEdit?(theme)
    }

    private func commitAll() {
        for id in stickers.keys { commit(id) }
    }
}

extension SkirzCardView: UIGestureRecognizerDelegate {
    public func gestureRecognizer(_ gesture: UIGestureRecognizer,
                                  shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

private enum SkirzKey {
    static var sticker: UInt8 = 0
}
