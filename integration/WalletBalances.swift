// MARK: - SKIRZ: wallet
//
// Injected by tools/apply.py into PeerInfoScreen.swift; move it to the wallet or
// stars component if that is where the balance row lives in your tag.
//
// Call site: route the displayed amount through these. A nil override falls back
// to the real balance, so the row never shows a blank where a number belongs.

private func skirzStars(for peerId: Int64, real: Double?) -> Double? {
    SkirzRuntime.shared.stars(for: peerId, real: real)
}

private func skirzGram(for peerId: Int64, real: Double?) -> Double? {
    SkirzRuntime.shared.gram(for: peerId, real: real)
}

private func skirzTransactionList(for peerId: Int64, kind: SkirzTxKind) -> [SkirzTx] {
    SkirzRuntime.shared.transactions(for: peerId, kind: kind)
}

private func skirzFormat(_ amount: Double, kind: SkirzTxKind) -> String {
    switch kind {
    case .stars: return String(format: "%.0f", amount)
    case .gram:  return String(format: "%.2f", amount)
    }
}
