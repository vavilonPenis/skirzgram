import Foundation

/// The single surface the Telegram fork calls into.
///
/// Integration points ask a question and get an answer that already accounts
/// for real state and local overrides, so the patched call site stays a
/// one-liner and never has to know about the store.
public final class SkirzRuntime {

    public static let shared = SkirzRuntime()

    private init() {}

    // MARK: - identity

    /// Self is stored under 0 so a user can decorate their own profile without
    /// knowing their numeric id before the first sync.
    public static let selfPeerId: Int64 = 0

    public func peerId(_ raw: Int64?) -> Int64 {
        raw ?? SkirzRuntime.selfPeerId
    }

    // MARK: - badge

    public struct Badge {
        public var premium: Bool
        public var verified: Bool
    }

    /// `real` is what Telegram itself reports. The override only ever adds,
    /// never removes, so a genuine Premium subscriber cannot accidentally lose
    /// the badge while editing decoration.
    public func badge(for peerId: Int64, real: (premium: Bool, verified: Bool)) -> Badge {
        guard let profile = SkirzStore.shared.profile(for: peerId) else {
            return Badge(premium: real.premium, verified: real.verified)
        }
        return Badge(premium: real.premium || profile.premium,
                     verified: real.verified || profile.verified)
    }

    // MARK: - text rows

    public func phone(for peerId: Int64, real: String?) -> String? {
        SkirzStore.shared.profile(for: peerId)?.phone ?? real
    }

    public func username(for peerId: Int64, real: String?) -> String? {
        SkirzStore.shared.profile(for: peerId)?.username ?? real
    }

    public func workHours(for peerId: Int64, real: String?) -> String? {
        SkirzStore.shared.profile(for: peerId)?.workHours ?? real
    }

    // MARK: - rating

    public func rating(for peerId: Int64, real: SkirzRating?) -> SkirzRating? {
        SkirzStore.shared.profile(for: peerId)?.rating ?? real
    }

    // MARK: - balances

    public func stars(for peerId: Int64, real: Double?) -> Double? {
        SkirzStore.shared.profile(for: peerId)?.stars ?? real
    }

    public func gram(for peerId: Int64, real: Double?) -> Double? {
        SkirzStore.shared.profile(for: peerId)?.gram ?? real
    }

    public func transactions(for peerId: Int64, kind: SkirzTxKind) -> [SkirzTx] {
        (SkirzStore.shared.profile(for: peerId)?.transactions ?? [])
            .filter { $0.kind == kind }
            .sorted { $0.date > $1.date }
    }

    // MARK: - gifts

    /// Local gifts appended after the real ones. Scheduled entries stay out of
    /// the list until their time passes, which is what makes "send later" look
    /// like it did something.
    public func gifts(for peerId: Int64, now: Date = Date()) -> [SkirzGift] {
        (SkirzStore.shared.profile(for: peerId)?.gifts ?? [])
            .filter { ($0.scheduledFor ?? .distantPast) <= now }
            .sorted { $0.addedAt < $1.addedAt }
    }

    /// Slugs the user added in the menu, in add order. The gift list hook
    /// resolves each against the server and appends the real gift.
    public func giftSlugs(for peerId: Int64) -> [String] {
        (SkirzStore.shared.profile(for: peerId)?.gifts ?? [])
            .sorted { $0.addedAt < $1.addedAt }
            .map { $0.slug }
    }

    public func cardTheme(for peerId: Int64, slug: String) -> SkirzCardTheme? {
        if let theme = SkirzStore.shared.profile(for: peerId)?.gifts
            .first(where: { $0.slug == slug })?
            .card {
            return theme
        }
        // A card seen from someone else's profile still matches a gift the user
        // added to their own list, so the self bucket is the fallback.
        return SkirzStore.shared.profile(for: SkirzRuntime.selfPeerId)?.gifts
            .first(where: { $0.slug == slug })?
            .card
    }

    // MARK: - theme

    public func theme(for peerId: Int64) -> SkirzTheme? {
        SkirzStore.shared.profile(for: peerId)?.theme
    }

    // MARK: - parsing helpers used by the menu

    /// Accepts `t.me/nft/PlushPepe-1`, `PlushPepe-1`, or a bare slug. Returns the
    /// slug only; the menu never needs the URL form.
    public static func giftSlug(from input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let range = text.range(of: "t.me/nft/") {
            text = String(text[range.upperBound...])
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "/?# "))
        guard !text.isEmpty, text.count <= 80 else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return text
    }

    /// `+7…` / `+888…` style numbers only. Anything else is refused rather than
    /// rendered into a phone row where it would look like a bug.
    public static func sanitizePhone(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("+") else { return nil }
        let digits = text.dropFirst()
        guard (7...15).contains(digits.count),
              digits.allSatisfy({ $0.isNumber }) else { return nil }
        return text
    }
}
