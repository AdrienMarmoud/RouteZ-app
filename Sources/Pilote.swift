import SwiftUI
import Combine
import UserNotifications

/// Relie la moto, le GPS et le carnet. Créé au lancement, même quand iOS réveille l'appli sans l'afficher.
final class Pilote: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Pilote()

    private let store = Store.shared, recorder = Recorder.shared, bike = Bike.shared
    private var links = Set<AnyCancellable>()
    private var conduite = Conduite()
    private var vigie = Vigie()
    /// La fin de sortie en cours vient d'ici, pas d'un appui.
    private var ending = false
    private var wasRunning = false
    private var told = false

    /// Jauge d'avant ce contact, et nombre de barres stable depuis.
    private var before: FuelReading?
    private var steady: (bars: Int, since: Date)?

    static var auto: Bool { UserDefaults.standard.object(forKey: "auto") as? Bool ?? true }
    static var alerts: Bool { UserDefaults.standard.object(forKey: "alertes") as? Bool ?? true }

    func start() {
        guard links.isEmpty else { return }
        UNUserNotificationCenter.current().delegate = self
        recorder.follow(bike)
        recorder.onPoint = { [bike] in bike.note(speed: $0, lean: $1) }
        bike.$infos.sink { [weak self] in self?.store.note($0) }.store(in: &links)
        // Captures automatiques : valeurs inventées, aucune automatisation.
        if UserDefaults.standard.bool(forKey: "apercu") {
            if UserDefaults.standard.bool(forKey: "direct") { bike.demo() }
            if UserDefaults.standard.bool(forKey: "enRoute") { recorder.demo() }
            return
        }
        // Publié juste avant le changement : on attend qu'il soit fait.
        bike.$canRead.removeDuplicates().filter { $0 }.receive(on: DispatchQueue.main)
            .sink { [bike] _ in if Self.auto { bike.startLive() } }.store(in: &links)
        bike.$live.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] in self?.contact($0) }.store(in: &links)
        bike.$infos.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.step() }.store(in: &links)
        recorder.$running.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] in self?.ride($0) }.store(in: &links)
        Timer.publish(every: 5, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.step(timer: true) }.store(in: &links)
        recorder.settle(into: store)
        bike.resume()
    }

    private func contact(_ on: Bool) {
        steady = nil
        told = false
        before = on ? store.book.fuelReading : nil
        if on { Task { await Tarifs.refresh() } }
        step()
    }

    private func step(timer: Bool = false) {
        let i = bike.infos, now = Date()
        // Le minuteur ne sert qu'à l'attente sans la moto : il ne doit pas compter deux fois la même vitesse.
        if timer, bike.live { return }
        let mine = recorder.running && recorder.ride?.auto == true
        if Self.auto || mine {
            switch conduite.step(now: now, live: bike.live, dash: i.speed, rpm: i.rpm, gps: recorder.speed,
                                 running: recorder.running, auto: mine, held: recorder.held) {
            case .arm(let on): recorder.arm(on && canLocate)
            case .start: startRide()
            case .hold: recorder.hold(true)
            case .resume: recorder.hold(false)
            case .finish: endRide()
            case nil: break
            }
        } else { recorder.arm(false) }
        guard bike.live else { return }
        if Self.alerts {
            for a in vigie.check(now: now, rpm: i.rpm, volts: i.volts, bars: i.fuelBars, range: i.range) { warn(a) }
        }
        checkFuel(i, now)
    }

    // MARK: Sortie

    /// iOS ne laisse démarrer le GPS appli fermée qu'avec la position sur « Toujours ».
    private var canLocate: Bool { recorder.canStartInBackground || UIApplication.shared.applicationState != .background }

    private func startRide() {
        if canLocate || recorder.armed, recorder.startAuto(store) { return }
        guard !told else { return }
        told = true
        notify("sortie", "Moto détectée", "Pour que la sortie démarre toute seule, mets la position de RouteZ sur « Toujours ».")
    }

    private func endRide() {
        ending = true
        guard let r = recorder.ride, r.km >= 0.3 else { recorder.discard(); return }
        recorder.finish(into: store)
        notify("sortie", "Sortie enregistrée", "\(String(format: "%.1f", r.km)) km en \(duration(r.moving)).")
    }

    private func ride(_ running: Bool) {
        defer { wasRunning = running }
        guard wasRunning, !running else { return }
        if !ending { conduite.blocked = true }
        ending = false
        guard Self.alerts else { return }
        let late = store.soon.filter { due("entretien-\($0)", every: 14 * 86400) }
        if !late.isEmpty { notify("entretien", "Entretien à prévoir", late.joined(separator: ", ")) }
    }

    // MARK: Essence et alertes

    private func checkFuel(_ i: Infos, _ now: Date) {
        guard let bars = i.fuelBars else { return }
        if bars >= 3 { UserDefaults.standard.removeObject(forKey: "alerte-fuel") }
        guard let old = before else { return }
        guard steady?.bars == bars else { steady = (bars, now); return }
        // La jauge est relue toutes les 30 secondes : au-delà, deux lectures sont d'accord.
        guard now.timeIntervalSince(steady?.since ?? now) > 35 else { return }
        if bars <= old.bars { before = nil; return }
        if let fill = store.detectFill(since: old, price: Tarifs.current) {
            before = nil
            let price = fill.price > 0 ? ", \(Int(fill.price.rounded())) €" : ""
            notify("plein", "Plein détecté", "Environ \(Int(fill.liters)) L\(price). Corrige-le dans Essence si besoin.")
        } else if i.range != nil { before = nil }
    }

    private func warn(_ a: Vigie.Alerte) {
        guard due("alerte-\(a.rawValue)", every: a == .fuel ? 12 * 3600 : 86400) else { return }
        switch a {
        case .fuel: notify("fuel", "Essence basse", bike.infos.range.map { "Environ \($0) km restants d'après la moto." } ?? "Il reste une barre au plus.")
        case .battery: notify("battery", "Batterie faible", "\(volts) moteur arrêté.")
        case .charge: notify("charge", "La batterie se charge mal", "\(volts) moteur tournant, au lieu de 14 V environ.")
        }
    }

    private var volts: String { String(format: "%.1f V", bike.infos.volts ?? 0) }

    /// Vrai si cette alerte n'a pas été donnée depuis `every` secondes. La note comme donnée.
    private func due(_ key: String, every: TimeInterval) -> Bool {
        let d = UserDefaults.standard
        if let last = d.object(forKey: key) as? Date, Date().timeIntervalSince(last) < every { return false }
        d.set(Date(), forKey: key)
        return true
    }

    private func notify(_ id: String, _ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    /// Montre aussi les alertes quand l'appli est ouverte.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

final class Demarrage: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Pilote.shared.start()
        return true
    }
}

/// Réglages de l'automatisation, dans Connexion et réglages.
struct AutoSection: View {
    @EnvironmentObject var recorder: Recorder
    @AppStorage("auto") private var auto = true
    @AppStorage("alertes") private var alerts = true

    var body: some View {
        Section {
            Toggle("Tout automatique", isOn: $auto)
            if auto, recorder.permission != .authorizedAlways { AutoriserToujours() }
            Toggle("Alertes", isOn: $alerts)
        } header: { Text("Automatique") } footer: {
            Text("Contact mis, RouteZ se connecte et lit la moto. La sortie démarre dès que tu roules et se termine 5 minutes après la coupure du contact. Ne ferme pas l'appli en la balayant vers le haut : iOS ne pourrait plus la réveiller. Coupe ce réglage avant d'utiliser Rideology.")
        }
        .tint(.lime)
    }
}

/// Demande la position « Toujours ». iOS ne pose la question qu'une fois : ensuite, il faut passer par Réglages.
struct AutoriserToujours: View {
    @EnvironmentObject var recorder: Recorder
    @AppStorage("toujoursDemande") private var asked = false
    @Environment(\.openURL) private var open

    var body: some View {
        Button(asked ? "Mettre la position sur « Toujours » dans Réglages" : "Autoriser la position « Toujours »", systemImage: "location.fill") {
            if asked || recorder.permission == .denied, let url = URL(string: UIApplication.openSettingsURLString) { open(url) } else { recorder.askAlways() }
            asked = true
        }
    }
}
