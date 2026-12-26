import Foundation
import Combine
import CoreLocation

/// Enregistre la sortie au GPS, y compris écran verrouillé.
final class Recorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var ride: Ride?
    @Published private(set) var points: [Point] = []
    @Published private(set) var speed = 0.0
    @Published private(set) var lean = 0.0
    @Published var denied = false

    /// Appelé à chaque point GPS d'une sortie : vitesse (km/h) et angle estimé (degrés).
    var onPoint: ((Double, Double) -> Void)?

    private weak var moto: Bike?
    private var reading: AnyCancellable?

    /// Ajoute au bilan de chaque sortie ce que la moto donne en direct.
    func follow(_ bike: Bike) {
        moto = bike
        // Le régime change plus vite que le GPS : son maximum est pris à chaque lecture.
        reading = bike.$infos.sink { [weak self] infos in
            guard let self, running, moto?.live == true, let rpm = infos.rpm, rpm > (ride?.bike?.maxRpm ?? 0) else { return }
            var b = ride?.bike ?? RideBike()
            b.maxRpm = rpm
            ride?.bike = b
        }
    }

    /// Un pas de GPS en roulant : temps dans le rapport engagé et essence consommée.
    private func add(_ infos: Infos, to ride: inout Ride, seconds: Double, km: Double) {
        var b = ride.bike ?? RideBike()
        if let g = infos.gear, b.gears.indices.contains(g) { b.gears[g] += seconds }
        if let c = infos.instantConsumption { b.liters += c * km / 100; b.litersKm += km }
        if let t = infos.temperature { b.maxTemperature = max(b.maxTemperature ?? t, t) }
        ride.bike = b
    }

    private let manager = CLLocationManager()
    private var last: CLLocation?
    private var waiting = false
    private var watching = false

    /// Vitesse GPS hors sortie, seulement pendant que le tableau de bord est affiché. Rien n'est enregistré.
    func watch(_ on: Bool) {
        watching = on
        guard !running else { return }
        if on, [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) {
            manager.startUpdatingLocation()
        } else {
            manager.stopUpdatingLocation()
            speed = 0
            located = false
        }
    }
    /// Une position récente et précise est reçue.
    @Published private(set) var located = false

    private struct Draft: Codable { var ride: Ride; var points: [Point] }
    private static var draftFile: URL { Store.folder.appendingPathComponent("en-cours.json") }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        // Reprend une sortie coupée par un plantage ou un redémarrage.
        if let data = try? Data(contentsOf: Self.draftFile), let d = try? JSONDecoder().decode(Draft.self, from: data) {
            ride = d.ride
            points = d.points
        }
    }

    var recovered: Bool { ride != nil && !running }
    @Published private(set) var running = false

    func start() {
        switch manager.authorizationStatus {
        case .notDetermined:
            waiting = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            denied = true
        default:
            begin()
        }
    }

    private func begin() {
        if ride == nil { ride = Ride(); points = [] }
        last = nil
        running = true
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    func finish(into store: Store) {
        manager.stopUpdatingLocation()
        running = false
        guard var r = ride else { return }
        r.end = points.last?.time ?? Date()
        if points.count > 1, !store.add(r, points: points) { writeDraft(); return }
        discard()
    }

    func discard() {
        manager.stopUpdatingLocation()
        running = false
        ride = nil
        points = []
        speed = 0
        lean = 0
        manager.allowsBackgroundLocationUpdates = false
        watch(watching)
        try? FileManager.default.removeItem(at: Self.draftFile)
    }

    /// Sortie inventée, uniquement pour les captures automatiques.
    func demo() {
        var r = Ride()
        r.meters = 48_200; r.moving = 2_520; r.maxSpeed = 104; r.maxLean = 38
        ride = r
        points = (0..<60).map { i in
            Point(lat: 45.76 - Double(i) * 1e-4, lon: 4.85 + 0.002 * sin(Double(i) / 12), alt: 200, speed: 94, time: Date())
        }
        speed = 94; lean = 24; running = true; located = true
    }

    private func writeDraft() {
        guard let ride else { return }
        try? JSONEncoder().encode(Draft(ride: ride, points: points)).write(to: Self.draftFile, options: .atomic)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard waiting, manager.authorizationStatus != .notDetermined else { return }
        waiting = false
        start()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let l = locations.last { located = l.horizontalAccuracy >= 0 && l.horizontalAccuracy < 30 }
        if !running {
            // Un point peut encore arriver juste après l'arrêt.
            if watching, let l = locations.last { speed = located ? max(0, l.speed) * 3.6 : 0 }
            return
        }
        guard var r = ride else { return }
        for l in locations where l.horizontalAccuracy >= 0 && l.horizontalAccuracy < 30 && l.timestamp >= r.start {
            let v = max(0, l.speed)
            speed = v * 3.6
            if let p = last {
                let dt = l.timestamp.timeIntervalSince(p.timestamp)
                guard dt > 0 else { continue }
                if v > 1 {
                    r.meters += l.distance(from: p)
                    if dt < 10 {
                        r.moving += dt
                        if dt < 2.5, let moto, moto.live { add(moto.infos, to: &r, seconds: dt, km: l.distance(from: p) / 1000) }
                    }
                }
                // Angle estimé : tan(angle) = vitesse x taux de virage / g.
                if v > 8, dt < 3, l.course >= 0, p.course >= 0 {
                    var turn = l.course - p.course
                    if turn > 180 { turn -= 360 }
                    if turn < -180 { turn += 360 }
                    let angle = atan(v * (turn * .pi / 180 / dt) / 9.81) * 180 / .pi
                    lean += (max(-55, min(55, angle)) - lean) * 0.5
                    r.maxLean = max(r.maxLean, abs(lean))
                } else { lean = 0 }
            }
            r.maxSpeed = max(r.maxSpeed, v * 3.6)
            last = l
            onPoint?(speed, lean)
            points.append(Point(lat: l.coordinate.latitude, lon: l.coordinate.longitude, alt: l.altitude, speed: v * 3.6, time: l.timestamp))
            if points.count % 30 == 0 { ride = r; writeDraft() }
        }
        ride = r
    }
}
