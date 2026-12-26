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
    /// Vitesse du compteur, en km/h.
    var speed: Int?
    /// Rapport engagé, 0 au point mort.
    var gear: Int?
    var volts: Double?
    var odometer: Int?
    var tripA: Double?
    var tripB: Double?
    var minutes: Int?
    /// Vraisemblables, mais pas encore comparées au tableau de bord.
    var averageSpeed: Int?
    /// Barres d'essence, de 0 à 6.
    var fuelBars: Int?
    /// Autonomie en km. Absente tant que la moto n'a pas roulé.
    var range: Int?
    var consumption: Double?
    /// Conso du moment, absente à l'arrêt et plafonnée à 100.
    var instantConsumption: Double?
    /// Température du moteur en degrés. Le décalage de 40 est déduit : 80 à 108 degrés pendant la première sortie.
    var temperature: Int?
    var reminders: Reminders?

    /// Lit une trame. Renvoie faux si elle n'est pas reconnue.
    @discardableResult mutating func read(_ data: Data) -> Bool {
        let b = [UInt8](data)
        guard b.count >= 2, b.count == Int(b[1]) + 2 else { return false }
        func big(_ i: Int, _ n: Int) -> Int { b[i..<(i + n)].reduce(0) { $0 << 8 | Int($1) } }
        switch (b[0], b.count) {
        case (0x01, 19):
            rpm = big(2, 2)
            // 8192 vaut 100 km/h.
            speed = Int((Double(big(4, 2)) * 100 / 8192).rounded())
            gear = b[18] <= 6 ? Int(b[18]) : nil
        case (0x02, 20):
            odometer = big(2, 3)
            tripA = Double(big(5, 3)) / 10
            tripB = Double(big(8, 3)) / 10
            consumption = Double(big(11, 2)) / 10
            minutes = big(15, 2)
            averageSpeed = Int(b[19])
            // Jauge dans 3 bits, autonomie dans les 10 bits suivants, 1023 quand elle est absente.
            let bars = Int(b[17] >> 2 & 7), km = big(17, 2) & 1023
            fuelBars = bars <= 6 ? bars : nil
            range = km < 1023 ? km : nil
        case (0x03, 14):
            odometer = big(4, 3)
            instantConsumption = big(2, 2) == 0xFFF ? nil : Double(big(2, 2)) / 10
            temperature = Int(b[8]) - 40
            volts = Double(b[11]) / 10
        case (0x07, 14):
            reminders = Reminders(serviceKm: big(5, 3), serviceDate: Reminders.day(b[2], b[3], b[4]),
                                  oilKmLeft: Int(b[11]) * 50, oilDate: Reminders.day(b[8], b[9], b[10]))
        default:
            return false
        }
        return true
    }
}

extension Infos {
    var gearText: String { gear.map { $0 == 0 ? "N" : "\($0)" } ?? "–" }
}

/// Échéances programmées dans le tableau de bord, souvent par le garage. La moto ne dit pas quels entretiens ont été faits.
struct Reminders: Codable, Equatable {
    var serviceKm: Int
    var serviceDate: Date?
    /// Kilomètres restants avant la vidange, par pas de 50.
    var oilKmLeft: Int
    var oilDate: Date?

    /// Le jour est dans les 5 bits du bas, l'année est comptée depuis 2000.
    static func day(_ d: UInt8, _ m: UInt8, _ y: UInt8) -> Date? {
        let day = Int(d & 0x1F), month = Int(m)
        guard (1...31).contains(day), (1...12).contains(month), y < 100 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: 2000 + Int(y), month: month, day: day, hour: 12))
    }
}

/// Dernière lecture des échéances de la moto, gardée dans le carnet.
struct ReminderReading: Codable, Equatable {
    var reminders: Reminders
    /// Compteur de la moto au moment de la lecture.
    var odometer: Int?
    var date = Date()
}
