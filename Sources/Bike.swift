import Foundation
import Combine
import CoreBluetooth

/// Liaison Bluetooth avec la moto. Elle liste, lit et écoute.
/// Elle n'envoie que les messages de `Demande` : compteurs et direct après un appui sur « Lire en direct »,
/// réglages après un appui sur un mode dans le scanner. Aucun ne change un réglage.
final class Bike: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    struct Found: Identifiable { let id: UUID; let name: String; let peripheral: CBPeripheral }

    @Published private(set) var found: [Found] = []
    @Published private(set) var state = "Bluetooth non démarré"
    /// Dernières lignes du journal, pour l'écran. Le journal complet est dans `lines`.
    @Published private(set) var log: [String] = []
    @Published private(set) var flux: [Flux] = []
    @Published private(set) var tableau: Tableau?
    @Published private(set) var connected: CBPeripheral?
    @Published private(set) var scanning = false
    /// Vrai entre l'appui sur « Lire en direct » et la déconnexion.
    @Published private(set) var live = false
    @Published private(set) var liveNote: String?
    @Published private(set) var infos = Infos()
    /// Le tableau est reconnu et ses deux canaux sont à l'écoute.
    @Published private(set) var canRead = false

    private var lines: [String] = []
    /// Lignes pas encore écrites sur le disque.
    private var unsaved: [String] = []
    private static var journal: URL { Store.folder.appendingPathComponent("journal-moto.txt") }
    private var counts: [String: Flux] = [:]
    private var refreshing = false
    private var latest = Infos()
    private var channel: CBCharacteristic?
    private var listening = Set<CBUUID>()
    private var timer: Timer?
    private var askedCounters = false
    private var central: CBCentralManager?
    private var wantsScan = false

    override init() {
        super.init()
        // Le journal survit à la fermeture de l'appli.
        if let text = try? String(contentsOf: Self.journal, encoding: .utf8) {
            lines = text.split(separator: "\n").map(String.init)
            log = Array(lines.suffix(40))
        }
    }

    func scan() {
        found = []
        wantsScan = true
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) } else { beginScan() }
    }

    private func beginScan() {
        guard wantsScan, let central, central.state == .poweredOn else { return }
        wantsScan = false
        scanning = true
        state = "Recherche en cours"
        central.scanForPeripherals(withServices: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in self?.stopScan() }
    }

    private func stopScan() {
        guard scanning else { return }
        central?.stopScan()
        scanning = false
        if connected == nil { state = found.isEmpty ? "Aucun appareil trouvé" : "Choisis ta moto" }
    }

    func connect(_ f: Found) {
        stopScan()
        state = "Connexion à \(f.name)"
        flux = []
        counts = [:]
        tableau = nil
        stopLive()
        liveNote = nil
        latest = Infos()
        infos = latest
        write("=== \(Date().formatted(date: .numeric, time: .shortened)) Appareil \(f.name)")
        connected = f.peripheral
        f.peripheral.delegate = self
        central?.connect(f.peripheral)
    }

    func disconnect() {
        if let p = connected { central?.cancelPeripheralConnection(p) }
    }

    // MARK: Direct

    private static let demandes = CBUUID(string: "40E288BD-B367-4C4A-A5F7-B4DFF69F09E7")
    private static let reponses: Set<CBUUID> = [CBUUID(string: "399AAFB7-4ED7-4334-8A9B-4075D9160FE3"), CBUUID(string: "160C5A35-EE8C-4141-87A3-A4632FA62B84")]

    func startLive() {
        guard canRead, !live else { return }
        live = true
        liveNote = nil
        send(.direct)
        // Le compteur et les trips changent lentement : une demande toutes les 30 secondes suffit.
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.send(.compteurs) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, live, latest.rpm == nil else { return }
            liveNote = "La moto n'a pas répondu. Prépare le journal dans Connexion et réglages, puis envoie-le."
        }
    }

    /// Lit les réglages pendant que la moto est dans un mode connu, pour retrouver où ce mode est écrit.
    func readSettings(mode: String) {
        guard live else { return }
        mark("MODE \(mode)")
        send(.reglages)
    }

    private func stopLive() {
        timer?.invalidate()
        timer = nil
        live = false
        canRead = false
        askedCounters = false
        channel = nil
        listening = []
    }

    private func send(_ demande: Demande) {
        guard live, let p = connected, p.state == .connected, let channel else { return }
        write("ENVOI \(demande.data.map { String(format: "%02X", $0) }.joined(separator: " "))")
        p.writeValue(demande.data, for: channel, type: .withResponse)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            write("Envoi refusé : \(error.localizedDescription)")
            liveNote = "La moto a refusé la demande. Prépare le journal dans Connexion et réglages, puis envoie-le."
        } else if latest.tripA == nil, timer != nil, !askedCounters {
            askedCounters = true
            send(.compteurs)
        }
    }

    private func checkReady() {
        canRead = tableau == .ancien1 && channel != nil && Self.reponses.isSubset(of: listening)
    }

    /// Vitesse et angle estimés au GPS, notés dans le journal pendant une sortie pour retrouver où la moto donne les siens. Jamais la position.
    func note(speed: Double, lean: Double) {
        if live { write("GPS \(String(format: "%.1f", speed)) km/h, angle \(String(format: "%.1f", lean))") }
    }

    /// Repère posé pendant la capture guidée, pour savoir ce que faisait la moto à cet instant.
    func mark(_ text: String) { write("### \(text)") }

    private func write(_ line: String) {
        lines.append("\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(line)")
        // Le début (services, premiers repères) est gardé : au-delà, seules les trames du milieu partent.
        if lines.count > 60_000 {
            lines.removeSubrange(2_000..<12_000)
            unsaved = []
            try? (lines.joined(separator: "\n") + "\n").write(to: Self.journal, atomically: true, encoding: .utf8)
        } else {
            unsaved.append(lines[lines.count - 1])
            if unsaved.count >= 50 { save() }
        }
        refresh()
    }

    private func save() {
        guard !unsaved.isEmpty else { return }
        let data = Data((unsaved.joined(separator: "\n") + "\n").utf8)
        unsaved = []
        if let handle = try? FileHandle(forWritingTo: Self.journal) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: Self.journal)
        }
    }

    func clearLog() {
        lines = []
        unsaved = []
        log = []
        try? FileManager.default.removeItem(at: Self.journal)
    }

    /// La moto peut envoyer des dizaines de trames par seconde : l'écran est rafraîchi au plus trois fois par seconde.
    private func refresh() {
        guard !refreshing else { return }
        refreshing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.33) { [weak self] in
            guard let self else { return }
            refreshing = false
            log = Array(lines.suffix(40))
            if infos != latest { infos = latest }
            flux = counts.values.sorted { $0.id < $1.id }
        }
    }

    func logFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("journal-moto.txt")
        do { try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }

    /// Captures automatiques : de vraies trames enregistrées, sans moto.
    func demo() {
        for hex in ["01110D66000000000000000000000000000000", "0212005131000718000718004100000104" + "1BFF2A", "030C0FFF005131004C000092FFFF",
                    // Échéances inventées.
                    "070C4F031B005DC05E091A460000"] {
            let b = stride(from: 0, to: hex.count, by: 2).compactMap { i in
                UInt8(hex.dropFirst(i).prefix(2), radix: 16)
            }
            latest.read(Data(b))
        }
        infos = latest
        live = true
    }

    // MARK: Central

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: state = "Bluetooth prêt"; beginScan()
        case .poweredOff: state = "Active le Bluetooth"
        case .unauthorized: state = "Autorise le Bluetooth dans Réglages"
        default: state = "Bluetooth indisponible"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String,
              !found.contains(where: { $0.id == peripheral.identifier }) else { return }
        let f = Found(id: peripheral.identifier, name: name, peripheral: peripheral)
        if name.lowercased().contains("kawasaki") { found.insert(f, at: 0) } else { found.append(f) }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        state = "Connecté"
        write("Connecté")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        state = "Connexion échouée"
        write("Échec : \(error?.localizedDescription ?? "inconnu")")
        save()
        stopLive()
        connected = nil
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        state = "Déconnecté"
        write("Déconnecté : \(error?.localizedDescription ?? "normal")")
        save()
        stopLive()
        connected = nil
    }

    // MARK: Périphérique

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error { write("Services illisibles : \(error.localizedDescription)") }
        let services = peripheral.services ?? []
        tableau = Tableau(services: services.map(\.uuid))
        if let tableau { write("Tableau : \(tableau.rawValue)") }
        for s in services {
            write("Service \(s.uuid)")
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            let p = c.properties
            var names: [String] = []
            if p.contains(.read) { names.append("lecture") }
            if p.contains(.notify) { names.append("notification") }
            if p.contains(.indicate) { names.append("indication") }
            if p.contains(.write) || p.contains(.writeWithoutResponse) { names.append("écriture") }
            write("  \(service.uuid) > \(c.uuid) [\(names.joined(separator: ", "))]")
            if c.uuid == Self.demandes { channel = c; checkReady() }
            if p.contains(.read) { peripheral.readValue(for: c) }
            if p.contains(.notify) || p.contains(.indicate) { peripheral.setNotifyValue(true, for: c) }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        write("Écoute \(characteristic.uuid) : \(error?.localizedDescription ?? (characteristic.isNotifying ? "active" : "arrêtée"))")
        if characteristic.isNotifying { listening.insert(characteristic.uuid) } else { listening.remove(characteristic.uuid) }
        checkReady()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error { write("\(characteristic.uuid) erreur : \(error.localizedDescription)"); return }
        let data = characteristic.value ?? Data()
        let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        write("\(characteristic.uuid) = \(hex)")
        if Self.reponses.contains(characteristic.uuid), latest.read(data), liveNote != nil, latest.rpm != nil { liveNote = nil }
        // Une même caractéristique peut porter plusieurs trames, distinguées par leur premier octet.
        let key = "\(characteristic.uuid.uuidString.prefix(8)) \(hex.prefix(2))"
        counts[key, default: Flux(id: key)].add(data)
    }
}
