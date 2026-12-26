import Foundation
import Combine
import CoreLocation
import UserNotifications
import UIKit

struct Point: Codable {
    var lat: Double, lon: Double, alt: Double, speed: Double, time: Date
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

struct Ride: Codable, Identifiable {
    var id = UUID()
    var name = "Sortie"
    var start = Date()
    var end = Date()
    var meters = 0.0
    var moving = 0.0
    var maxSpeed = 0.0
    var maxLean = 0.0
    /// Démarrée toute seule par la moto.
    var auto: Bool?
    /// Absent si la moto n'était pas lue pendant la sortie.
    var bike: RideBike?
    var km: Double { meters / 1000 }
    var average: Double { moving > 0 ? meters / moving * 3.6 : 0 }
}

/// Ce que la moto a donné pendant une sortie.
struct RideBike: Codable {
    var maxRpm = 0
    /// Secondes roulées dans chaque rapport, le point mort en premier.
    var gears = [Double](repeating: 0, count: 7)
    /// Essence d'après la conso du moment, et les kilomètres sur lesquels elle a été lue.
    var liters = 0.0
    var litersKm = 0.0
    var maxTemperature: Int?
    /// L/100 km, seulement après une distance suffisante pour avoir un sens.
    var consumption: Double? { litersKm >= 1 ? liters / litersKm * 100 : nil }
}

struct Fill: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var km = 0.0
    var liters = 0.0
    var price = 0.0
    var full = true
    /// Plein détecté par la jauge : litres et prix sont des estimations, à corriger.
    var estimated: Bool?
}

struct Service: Codable, Identifiable {
    var id = UUID()
    var task = "oil"
    var date = Date()
    var km = 0.0
    var cost = 0.0
    var note = ""
}

/// Intervalles 2020-2024 : à comparer au manuel de la moto.
struct Plan: Identifiable {
    let id: String, name: String, km: Double, months: Int
    static let all = [
        Plan(id: "lube", name: "Graissage de la chaîne", km: 600, months: 0),
        Plan(id: "slack", name: "Tension de la chaîne", km: 1000, months: 0),
        Plan(id: "oil", name: "Huile moteur et filtre", km: 12000, months: 12),
        Plan(id: "check", name: "Révision, points de contrôle", km: 12000, months: 12),
        Plan(id: "plugs", name: "Bougies", km: 12000, months: 0),
        Plan(id: "air", name: "Filtre à air", km: 12000, months: 0),
        Plan(id: "valves", name: "Jeu aux soupapes", km: 24000, months: 0),
        Plan(id: "fuelfilter", name: "Filtre à essence", km: 24000, months: 0),
        Plan(id: "brake", name: "Liquide de frein", km: 24000, months: 24),
        Plan(id: "stem", name: "Roulements de direction", km: 24000, months: 24),
        Plan(id: "coolant", name: "Liquide de refroidissement", km: 36000, months: 36),
        Plan(id: "brakehose", name: "Durites de frein", km: 0, months: 48),
        Plan(id: "fuelhose", name: "Durites d'essence", km: 0, months: 60),
        Plan(id: "ct", name: "Contrôle technique", km: 0, months: 36),
    ]
}

struct Due { var ratio: Double, text: String }

struct Book: Codable {
    var odometer = 0.0
    var rides: [Ride] = []
    var fills: [Fill] = []
    var services: [Service] = []
    var parkedLat: Double?
    var parkedLon: Double?
    var parkedAt: Date?
    var riderNotes = ""
    var fuelReading: FuelReading?
    var reminderReading: ReminderReading?
    var lastInfos: LastInfos?
}

extension Book {
    /// Le compteur part de la dernière lecture de la moto, plus les sorties faites depuis.
    mutating func catchUp() {
        guard let last = lastInfos else { return }
        odometer = max(odometer, Double(last.odometer) + rides.filter { $0.start > last.date }.map(\.km).reduce(0, +))
    }
}

/// Derniers compteurs lus sur la moto, pour le tableau de bord quand elle est déconnectée.
struct LastInfos: Codable {
    var odometer: Int, tripA: Double
    var tripB: Double?, minutes: Int?, volts: Double?
    var date = Date()
}

final class Store: ObservableObject {
    /// Partagé avec `Pilote`, qui travaille aussi quand l'appli est réveillée sans écran.
    static let shared = Store()
    @Published var book = Book() { didSet { save() } }
    @Published var problem: String?
    static let tank = 17.0
    private var loaded = false
    private var waiting: AnyCancellable?

    static var folder: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var file: URL { folder.appendingPathComponent("carnet.json") }
    static func trackFile(_ id: UUID) -> URL { folder.appendingPathComponent("trace-\(id.uuidString).json") }

    init() {
        // Réveillée par la moto avant le premier déverrouillage, l'appli ne peut pas lire le carnet : ne surtout pas l'écraser.
        if FileManager.default.fileExists(atPath: Self.file.path), (try? Data(contentsOf: Self.file)) == nil {
            waiting = NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)
                .merge(with: NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification))
                .sink { [weak self] _ in self?.load() }
        } else { load() }
    }

    private func load() {
        guard !loaded else { return }
        if FileManager.default.fileExists(atPath: Self.file.path), (try? Data(contentsOf: Self.file)) == nil { return }
        waiting = nil
        if let data = try? Data(contentsOf: Self.file) {
            do {
                book = try JSONDecoder().decode(Book.self, from: data)
                book.catchUp()
            } catch {
                // On garde le fichier illisible au lieu de l'écraser.
                try? FileManager.default.moveItem(at: Self.file, to: Self.folder.appendingPathComponent("carnet-illisible-\(Int(Date().timeIntervalSince1970)).json"))
                problem = "Le carnet n'a pas pu être lu. L'ancien fichier est conservé."
            }
        }
        loaded = true
    }

    private func save() {
        guard loaded else { return }
        do { try JSONEncoder().encode(book).write(to: Self.file, options: .atomic) } catch {
            problem = "Enregistrement impossible : \(error.localizedDescription)"
        }
    }

    func track(_ id: UUID) -> [Point] {
        guard let data = try? Data(contentsOf: Self.trackFile(id)) else { return [] }
        return (try? JSONDecoder().decode([Point].self, from: data)) ?? []
    }

    func add(_ ride: Ride, points: [Point]) -> Bool {
        do { try JSONEncoder().encode(points).write(to: Self.trackFile(ride.id), options: .atomic) } catch {
            problem = "La trace n'a pas pu être enregistrée."
            return false
        }
        var b = book
        b.rides.insert(ride, at: 0)
        // Si la moto a été lue pendant la sortie, son compteur compte déjà ces kilomètres.
        if b.odometer > 0, (b.lastInfos?.date ?? .distantPast) < ride.start { b.odometer += ride.km }
        if let p = points.last { b.parkedLat = p.lat; b.parkedLon = p.lon; b.parkedAt = p.time }
        book = b
        return true
    }

    func delete(_ ride: Ride) {
        book.rides.removeAll { $0.id == ride.id }
        try? FileManager.default.removeItem(at: Self.trackFile(ride.id))
    }

    func restore(from url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do { book = try JSONDecoder().decode(Book.self, from: Data(contentsOf: url)); book.catchUp() } catch {
            problem = "Ce fichier n'est pas une sauvegarde RouteZ."
        }
    }

    // MARK: Entretien

    func due(_ plan: Plan) -> Due? {
        guard let last = book.services.filter({ $0.task == plan.id }).max(by: { $0.date < $1.date }) else { return nil }
        var ratio = -1.0, texts: [String] = []
        if plan.km > 0, last.km > 0 {
            let left = last.km + plan.km - book.odometer
            ratio = 1 - left / plan.km
            texts.append(left >= 0 ? "dans \(Int(left)) km" : "dépassé de \(Int(-left)) km")
        }
        if plan.months > 0, let date = Calendar.current.date(byAdding: .month, value: plan.months, to: last.date) {
            ratio = max(ratio, 1 - date.timeIntervalSinceNow / date.timeIntervalSince(last.date))
            let day = date.formatted(date: .abbreviated, time: .omitted)
            texts.append(date > Date() ? "avant le \(day)" : "dépassé depuis le \(day)")
        }
        return texts.isEmpty ? nil : Due(ratio: ratio, text: texts.joined(separator: " ou "))
    }

    /// Échéances programmées dans la moto, la plus pressée d'abord. Vide tant qu'elles n'ont pas été lues.
    var bikeDues: [(name: String, due: Due)] {
        guard let reading = book.reminderReading else { return [] }
        let r = reading.reminders
        let ridden = book.rides.filter { $0.end > reading.date }.map(\.km).reduce(0, +)
        func due(_ left: Double?, _ date: Date?) -> Due? {
            var ratio = -1.0, texts: [String] = []
            if let left {
                ratio = 1 - left / 12_000
                texts.append(left > 0 ? "dans \(Int(left)) km" : "dépassé de \(Int(-left)) km")
            }
            if let date {
                let late = date < Calendar.current.startOfDay(for: Date())
                ratio = max(ratio, late ? 1 : 1 - date.timeIntervalSinceNow / (365 * 86400))
                texts.append("\(late ? "dépassé depuis le" : "avant le") \(date.formatted(date: .abbreviated, time: .omitted))")
            }
            return texts.isEmpty ? nil : Due(ratio: ratio, text: texts.joined(separator: ratio >= 1 ? ", " : " ou "))
        }
        let service = r.serviceKm > 0 ? reading.odometer.map { Double(r.serviceKm - $0) - ridden } : nil
        let oil = r.oilKmLeft > 0 || r.oilDate != nil ? Double(r.oilKmLeft) - ridden : nil
        return [(r.serviceKm > 0 ? "Révision à \(r.serviceKm.formatted()) km" : "Révision", due(service, r.serviceDate)), ("Vidange", due(oil, r.oilDate))]
            .compactMap { name, due in due.map { (name: name, due: $0) } }
            .sorted { $0.due.ratio > $1.due.ratio }
    }

    /// Entretiens dépassés ou tout proches : ceux de la moto, puis ceux du carnet.
    var soon: [String] {
        bikeDues.filter { $0.due.ratio >= 0.95 }.map(\.name) + Plan.all.filter { (due($0)?.ratio ?? 0) >= 0.95 }.map(\.name)
    }

    // MARK: Essence

    /// Jauge lue sur la moto, oubliée dès qu'un plein plus récent est noté.
    var fuelReading: FuelReading? {
        guard let r = book.fuelReading, !book.fills.contains(where: { $0.date > r.date }) else { return nil }
        return r
    }

    /// Garde la dernière jauge et les échéances lues, sans réécrire le carnet à chaque trame.
    func note(_ infos: Infos) {
        // Une connexion remet `infos` à zéro : ne rien écrire tant que les compteurs ne sont pas relus.
        if let km = infos.odometer, let trip = infos.tripA {
            let old = book.lastInfos
            if Date().timeIntervalSince(old?.date ?? .distantPast) > 60 || old?.odometer != km || (old?.volts == nil && infos.volts != nil) {
                // La moto fait foi.
                book.odometer = Double(km)
                book.lastInfos = LastInfos(odometer: km, tripA: trip, tripB: infos.tripB, minutes: infos.minutes, volts: infos.volts)
            }
        }
        if let r = infos.reminders, book.reminderReading?.reminders != r || Date().timeIntervalSince(book.reminderReading?.date ?? .distantPast) > 3600 {
            book.reminderReading = ReminderReading(reminders: r, odometer: infos.odometer)
        }
        guard loaded, let bars = infos.fuelBars else { return }
        if let r = book.fuelReading, r.bars == bars, r.consumption == infos.consumption, r.range == infos.range || infos.range == nil, Date().timeIntervalSince(r.date) < 60 { return }
        book.fuelReading = FuelReading(bars: bars, consumption: infos.consumption, range: infos.range)
    }

    /// Compare la jauge d'avant l'arrêt à celle d'après. Renvoie le plein ajouté, s'il y en a un.
    func detectFill(since before: FuelReading, price: Double?) -> Fill? {
        guard let now = book.fuelReading, now.date > before.date, !book.fills.contains(where: { $0.date > before.date }),
              let liters = Ravitaillement.liters(before: before, after: now, tank: Self.tank) else { return nil }
        // Datée de la lecture : la jauge qui l'a révélé reste valable.
        let fill = Fill(date: now.date, km: book.odometer, liters: liters, price: price.map { ($0 * liters * 100).rounded() / 100 } ?? 0,
                        full: now.bars == 6, estimated: true)
        book.fills.append(fill)
        return fill
    }

    /// Ce qu'il manque pour remplir le réservoir.
    var missing: Manque? {
        if let r = fuelReading { return Manque(bars: r.bars, tank: Self.tank) }
        return tankLevel.map { Manque(level: $0, tank: Self.tank) }
    }

    /// Consommation de plein à plein, en L/100 km.
    var consumption: Double? {
        var previous: Double?, liters = 0.0, total = 0.0, distance = 0.0
        for fill in book.fills.sorted(by: { $0.km < $1.km }) {
            // Un plein estimé fausserait le calcul : on repart du suivant.
            if fill.estimated == true { previous = nil; liters = 0; continue }
            if previous != nil { liters += fill.liters }
            guard fill.full else { continue }
            if let p = previous, fill.km > p { total += liters; distance += fill.km - p }
            previous = fill.km
            liters = 0
        }
        return distance > 0 ? total / distance * 100 : nil
    }

    var range: Double? {
        guard let c = consumption, let last = book.fills.max(by: { $0.km < $1.km }), last.full else { return nil }
        return max(0, Self.tank / c * 100 - (book.odometer - last.km))
    }

    /// Part du réservoir encore pleine, estimée depuis le dernier plein complet.
    var tankLevel: Double? {
        guard let c = consumption, c > 0, let r = range else { return nil }
        return min(1, r / (Self.tank / c * 100))
    }

    // MARK: Export

    func gpx(_ ride: Ride) -> URL? {
        let iso = ISO8601DateFormatter()
        let body = track(ride.id).map {
            "<trkpt lat=\"\($0.lat)\" lon=\"\($0.lon)\"><ele>\($0.alt)</ele><time>\(iso.string(from: $0.time))</time></trkpt>"
        }.joined(separator: "\n")
        let text = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<gpx version=\"1.1\" creator=\"RouteZ\" xmlns=\"http://www.topografix.com/GPX/1/1\"><trk><trkseg>\n\(body)\n</trkseg></trk></gpx>"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sortie-\(Int(ride.start.timeIntervalSince1970)).gpx")
        do { try text.write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }
}
