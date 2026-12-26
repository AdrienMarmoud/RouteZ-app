import Foundation

/// Dernière lecture de la jauge sur la moto, gardée dans le carnet.
struct FuelReading: Codable, Equatable {
    var bars: Int
    var consumption: Double?
    var range: Int?
    var date = Date()
}

enum Carburant: String, CaseIterable, Identifiable {
    case e10, sp95, sp98
    var id: String { rawValue }
    var name: String { switch self { case .e10: "SP95-E10"; case .sp95: "SP95"; case .sp98: "SP98" } }
}

/// Litres qui manquent dans le réservoir. Une barre couvre une plage, pas une valeur exacte.
struct Manque: Equatable {
    var low: Double, high: Double

    /// Suppose que les 6 barres se partagent le réservoir à parts égales.
    init(bars: Int, tank: Double) {
        let b = Double(min(6, max(1, bars)))
        low = tank * (6 - b) / 6
        high = tank * (7 - b) / 6
    }
    init(level: Double, tank: Double) {
        low = tank * (1 - min(1, max(0, level)))
        high = low
    }

    /// « 3 à 6 L », « moins de 3 L » ou « environ 5 L ». `price` vaut 1 pour des litres.
    func text(price: Double = 1, unit: String) -> String {
        let a = Int((low * price).rounded()), b = Int((high * price).rounded(.up))
        if low == high { return a < 1 ? "moins de 1 \(unit)" : "environ \(a) \(unit)" }
        return a < 1 ? "moins de \(b) \(unit)" : "\(a) à \(b) \(unit)"
    }
}

/// Prix moyens en France, données publiques du ministère de l'Économie. La demande ne contient ni position ni identité.
struct Tarifs: Codable, Equatable {
    var prices: [String: Double]
    var date = Date()

    static let url = URL(string: "https://data.economie.gouv.fr/api/explore/v2.1/catalog/datasets/prix-des-carburants-en-france-flux-instantane-v2/records?select=avg(e10_prix)%20as%20e10%2Cavg(sp95_prix)%20as%20sp95%2Cavg(sp98_prix)%20as%20sp98&limit=1")!

    init?(json: Data) {
        struct Reply: Decodable { let results: [[String: Double?]] }
        guard let row = (try? JSONDecoder().decode(Reply.self, from: json))?.results.first else { return nil }
        prices = row.compactMapValues { $0 }.filter { (0.5...5).contains($0.value) }
        if prices.isEmpty { return nil }
    }
}
