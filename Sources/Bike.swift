import Foundation
import Combine
import CoreBluetooth

/// Explorateur Bluetooth en LECTURE SEULE.
/// Il liste, lit et écoute. Il n'envoie aucune commande à la moto : ne pas ajouter
/// de writeValue tant que le protocole de la Z900 n'est pas établi par des captures.
final class Bike: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    struct Found: Identifiable { let id: UUID; let name: String; let peripheral: CBPeripheral }

    @Published private(set) var found: [Found] = []
    @Published private(set) var state = "Bluetooth non démarré"
    @Published private(set) var log: [String] = []
    @Published private(set) var connected: CBPeripheral?
    @Published private(set) var scanning = false

    private var central: CBCentralManager?
    private var wantsScan = false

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
        log = []
        write("Appareil \(f.name)")
        connected = f.peripheral
        f.peripheral.delegate = self
        central?.connect(f.peripheral)
    }

    func disconnect() {
        if let p = connected { central?.cancelPeripheralConnection(p) }
    }

    private func write(_ line: String) {
        log.append("\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(line)")
        if log.count > 5000 { log.removeFirst(500) }
    }

    func logFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("journal-moto.txt")
        do { try log.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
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
        connected = nil
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        state = "Déconnecté"
        write("Déconnecté : \(error?.localizedDescription ?? "normal")")
        connected = nil
    }

    // MARK: Périphérique

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for s in peripheral.services ?? [] {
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
            if p.contains(.read) { peripheral.readValue(for: c) }
            if p.contains(.notify) || p.contains(.indicate) { peripheral.setNotifyValue(true, for: c) }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        write("Écoute \(characteristic.uuid) : \(error?.localizedDescription ?? (characteristic.isNotifying ? "active" : "arrêtée"))")
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error { write("\(characteristic.uuid) erreur : \(error.localizedDescription)"); return }
        let hex = (characteristic.value ?? Data()).map { String(format: "%02X", $0) }.joined(separator: " ")
        write("\(characteristic.uuid) = \(hex)")
    }
}
