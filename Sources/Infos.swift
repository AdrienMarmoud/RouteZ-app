import Foundation

/// Messages que RouteZ a le droit d'envoyer à la moto. Rien d'autre ne doit être écrit.
/// Ce sont ceux de Rideology, relevés sur une Z900 2020. Rideology envoie aussi l'heure (05), le nom du téléphone (13)
/// et d'autres messages : ils changent quelque chose ou leur rôle est inconnu, ne pas les ajouter.
enum Demande: UInt8 {
    case compteurs = 0x01, direct = 0x02, reglages = 0x06
    var data: Data { Data([rawValue] + [UInt8](repeating: 0, count: 19)) }
}

/// Valeurs lues sur le tableau de bord 2019-2024 de type 1. Voir « Bluetooth » dans le README pour ce qui est confirmé.
struct Infos: Equatable {
    var rpm: Int?
    var volts: Double?
    var odometer: Int?
    var tripA: Double?
    var tripB: Double?
    var minutes: Int?
    /// Vraisemblables, mais pas encore comparées au tableau de bord.
    var averageSpeed: Int?
    /// Barres d'essence, de 0 à 6.
    var fuelBars: Int?
    var consumption: Double?
    var rawTemperature: Int?

    /// Lit une trame. Renvoie faux si elle n'est pas reconnue.
    @discardableResult mutating func read(_ data: Data) -> Bool {
        let b = [UInt8](data)
        guard b.count >= 2, b.count == Int(b[1]) + 2 else { return false }
        func big(_ i: Int, _ n: Int) -> Int { b[i..<(i + n)].reduce(0) { $0 << 8 | Int($1) } }
        switch (b[0], b.count) {
        case (0x01, 19):
            rpm = big(2, 2)
        case (0x02, 20):
            odometer = big(2, 3)
            tripA = Double(big(5, 3)) / 10
            tripB = Double(big(8, 3)) / 10
            consumption = Double(big(11, 2)) / 10
            minutes = big(15, 2)
            averageSpeed = Int(b[19])
            // Les 10 bits suivants valent 1023, « absent » : la jauge serait dans les 6 bits du haut.
            let bars = Int(b[17] >> 2)
            fuelBars = bars <= 6 ? bars : nil
        case (0x03, 14):
            odometer = big(4, 3)
            rawTemperature = Int(b[8])
            volts = Double(b[11]) / 10
        default:
            return false
        }
        return true
    }
}
