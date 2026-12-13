import Foundation

// MARK: - Local-only profile decoration
//
// Every value here lives on the device. Nothing is sent to Telegram, nothing
// mutates the real account. The receiver of a screenshot sees a decorated
// profile; the server does not know it exists.

public enum SkirzTxKind: String, Codable, CaseIterable {
    case stars
    case gram

    public var title: String {
        switch self {
        case .stars: return "Stars"
        case .gram:  return "GRAM"
        }
    }
}

public struct SkirzTx: Codable, Identifiable, Equatable {
    public var id: UUID
    public var kind: SkirzTxKind
    public var amount: Double
    public var date: Date
    public var note: String?

    public init(kind: SkirzTxKind, amount: Double, date: Date = Date(), note: String? = nil) {
        self.id = UUID()
        self.kind = kind
        self.amount = amount
        self.date = date
        self.note = note
    }
}

/// Rating ring on the profile header. `levelStart` and `points` fill the bar;
/// `nextThreshold` is where the bar ends. All synthetic.
public struct SkirzRating: Codable, Equatable {
    public var level: Int
    public var points: Int
    public var levelStart: Int
    public var nextThreshold: Int?
    public var daysLeft: Int?
    public var delta: Int?

    public init(level: Int = 1,
                points: Int = 0,
                levelStart: Int = 0,
                nextThreshold: Int? = nil,
                daysLeft: Int? = nil,
                delta: Int? = nil) {
        self.level = level
        self.points = points
        self.levelStart = levelStart
        self.nextThreshold = nextThreshold
        self.daysLeft = daysLeft
        self.delta = delta
    }

    /// 0…1 for the progress bar. Guards against a threshold at or below the
    /// start point, which would divide by zero on screen.
    public var progress: Double {
        guard let next = nextThreshold, next > levelStart else { return 0 }
        let span = Double(next - levelStart)
        let done = Double(points - levelStart)
        return min(1, max(0, done / span))
    }
}

/// A sticker placed on a gift card. Coordinates are normalised 0…1 of the card
/// rect so the layout survives any screen size.
public struct SkirzSticker: Codable, Equatable, Identifiable {
    public var id: UUID
    public var asset: String        // emoji, or a name inside the SkirzUI bundle
    public var x: Double
    public var y: Double
    public var scale: Double
    public var rotation: Double     // radians

    public init(asset: String, x: Double = 0.5, y: Double = 0.5,
                scale: Double = 1.0, rotation: Double = 0) {
        self.id = UUID()
        self.asset = asset
        self.x = x
        self.y = y
        self.scale = scale
        self.rotation = rotation
    }
}

public struct SkirzTheme: Codable, Equatable {
    public var topHex: String
    public var bottomHex: String
    public var textHex: String
    public var overlayAlpha: Double

    public init(topHex: String = "#1E2A38",
                bottomHex: String = "#0B1116",
                textHex: String = "#E8F0F4",
                overlayAlpha: Double = 0.0) {
        self.topHex = topHex
        self.bottomHex = bottomHex
        self.textHex = textHex
        self.overlayAlpha = overlayAlpha
    }

    public static let `default` = SkirzTheme()
}

public struct SkirzCardTheme: Codable, Equatable {
    public var topHex: String
    public var bottomHex: String
    public var stickers: [SkirzSticker]

    public init(topHex: String = "#2A1E38",
                bottomHex: String = "#120B18",
                stickers: [SkirzSticker] = []) {
        self.topHex = topHex
        self.bottomHex = bottomHex
        self.stickers = stickers
    }

    public static let `default` = SkirzCardTheme()
}

public struct SkirzGift: Codable, Identifiable, Equatable {
    public var id: UUID
    public var slug: String
    public var title: String
    public var addedAt: Date
    public var card: SkirzCardTheme?
    public var scheduledFor: Date?

    public init(slug: String, title: String, addedAt: Date = Date(),
                card: SkirzCardTheme? = nil, scheduledFor: Date? = nil) {
        self.id = UUID()
        self.slug = slug
        self.title = title
        self.addedAt = addedAt
        self.card = card
        self.scheduledFor = scheduledFor
    }
}

/// Everything a single peer can look like on this device.
public struct SkirzProfile: Codable, Equatable {
    public var premium: Bool = false
    public var verified: Bool = false

    public var phone: String?
    public var username: String?
    public var workHours: String?

    public var rating: SkirzRating?

    public var stars: Double?
    public var gram: Double?

    public var gifts: [SkirzGift] = []
    public var transactions: [SkirzTx] = []

    public var theme: SkirzTheme?

    public init() {}

    public var isEmpty: Bool {
        !premium && !verified
            && phone == nil && username == nil && workHours == nil
            && rating == nil && stars == nil && gram == nil
            && gifts.isEmpty && transactions.isEmpty && theme == nil
    }
}
