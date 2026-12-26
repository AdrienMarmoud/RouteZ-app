import Foundation

/// Décide quand une sortie automatique commence, attend et se termine. Sans GPS ni Bluetooth, pour pouvoir être testé seul.
struct Conduite {
    /// Vitesses en km/h.
    static let starting = 8, stopped = 5.0, rolling = 15.0
    /// Attente après la coupure du contact, le temps d'un arrêt court.
    static let patience: TimeInterval = 300

    enum Action: Equatable { case arm(Bool), start, hold, resume, finish }

    /// La sortie a été terminée à la main : rien ne redémarre avant la prochaine coupure de contact.
    var blocked = false
    private var fast = 0
    private var lastDash = 0
    private var heldSince: Date?

    /// `auto` : une sortie démarrée toute seule est en cours. `dash` et `rpm` viennent de la moto, `gps` du téléphone.
    mutating func step(now: Date, live: Bool, dash: Int?, rpm: Int?, gps: Double, running: Bool, auto: Bool, held: Bool) -> Action? {
        if live, let dash { lastDash = dash }
        if running {
            fast = 0
            guard auto else { return nil }
            if live {
                heldSince = nil
                return held ? .resume : nil
            }
            if held {
                if heldSince == nil { heldSince = now }
                return now.timeIntervalSince(heldSince ?? now) >= Self.patience ? .finish : nil
            }
            heldSince = nil
            // Coupure à l'arrêt : le contact. En roulant : le Bluetooth, et la sortie continue au GPS.
            let still = Double(lastDash) < Self.stopped || gps < Self.stopped
            lastDash = Int(Self.rolling)
            return still ? .hold : nil
        }
        heldSince = nil
        guard live else {
            blocked = false
            fast = 0
            lastDash = 0
            return .arm(false)
        }
        guard !blocked else { return .arm(false) }
        fast = (dash ?? 0) >= Self.starting ? fast + 1 : 0
        if fast >= 2 { return .start }
        return .arm((rpm ?? 0) > 500)
    }
}

/// Repère ce qui mérite une alerte, à partir des valeurs de la moto.
struct Vigie {
    enum Alerte: String { case fuel, battery, charge }
    private var since: [Alerte: Date] = [:]

    /// Une valeur doit durer : le démarreur fait chuter la tension, et l'essence bouge dans le réservoir.
    mutating func check(now: Date, rpm: Int?, volts: Double?, bars: Int?, range: Int?) -> [Alerte] {
        var found: [Alerte] = []
        func watch(_ a: Alerte, _ on: Bool, _ delay: TimeInterval) {
            guard on else { since[a] = nil; return }
            if since[a] == nil { since[a] = now }
            if now.timeIntervalSince(since[a] ?? now) >= delay { found.append(a) }
        }
        watch(.fuel, (bars ?? 6) <= 1 || (range ?? 999) <= 40, 35)
        watch(.battery, rpm == 0 && (volts ?? 13) < 11.8, 10)
        watch(.charge, (rpm ?? 0) > 2000 && (volts ?? 14) < 13, 30)
        return found
    }
}
