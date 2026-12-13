import Foundation

/// Persisted, per-peer decoration store.
///
/// One JSON file under Application Support. Writes are atomic and serialised on
/// a private queue, so a menu edit racing a profile render never produces a
/// half-written file. Reads go through `snapshot`, which copies under the same
/// lock — callers never hold a reference into mutable state.
public final class SkirzStore {

    public static let shared = SkirzStore()

    public static let changedNotification = Notification.Name("SkirzStoreChanged")

    private let queue = DispatchQueue(label: "app.skirz.store", qos: .utility)
    private var profiles: [Int64: SkirzProfile] = [:]
    private var loaded = false
    private let fileURL: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.fileURL = base.appendingPathComponent("skirzgram.json")
    }

    // MARK: - reads

    public func profile(for peerId: Int64) -> SkirzProfile? {
        queue.sync {
            loadIfNeeded()
            return profiles[peerId]
        }
    }

    public func allPeerIds() -> [Int64] {
        queue.sync {
            loadIfNeeded()
            return Array(profiles.keys)
        }
    }

    public var isNotEmpty: Bool {
        queue.sync {
            loadIfNeeded()
            return !profiles.isEmpty
        }
    }

    // MARK: - writes

    /// Mutating accessor. The block runs on the store queue, so it must not
    /// call back into `SkirzStore` or touch UIKit.
    public func mutate(_ peerId: Int64, _ block: (inout SkirzProfile) -> Void) {
        queue.sync {
            loadIfNeeded()
            var profile = profiles[peerId] ?? SkirzProfile()
            block(&profile)
            if profile.isEmpty {
                profiles.removeValue(forKey: peerId)
            } else {
                profiles[peerId] = profile
            }
            persist()
        }
        NotificationCenter.default.post(name: SkirzStore.changedNotification,
                                        object: nil,
                                        userInfo: ["peerId": peerId])
    }

    public func set(_ profile: SkirzProfile, for peerId: Int64) {
        mutate(peerId) { $0 = profile }
    }

    public func reset(peerId: Int64) {
        queue.sync {
            loadIfNeeded()
            profiles.removeValue(forKey: peerId)
            persist()
        }
        NotificationCenter.default.post(name: SkirzStore.changedNotification,
                                        object: nil,
                                        userInfo: ["peerId": peerId])
    }

    public func resetAll() {
        queue.sync {
            profiles.removeAll()
            persist()
        }
        NotificationCenter.default.post(name: SkirzStore.changedNotification, object: nil)
    }

    // MARK: - disk

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        // A corrupted file is discarded rather than half-applied: the store is
        // decoration, losing it costs the user nothing but a fresh start.
        profiles = (try? decoder.decode([String: SkirzProfile].self, from: data))?
            .reduce(into: [:]) { result, pair in
                if let key = Int64(pair.key) { result[key] = pair.value }
            } ?? [:]
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        let wire = profiles.reduce(into: [String: SkirzProfile]()) { result, pair in
            result[String(pair.key)] = pair.value
        }
        guard let data = try? encoder.encode(wire) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
