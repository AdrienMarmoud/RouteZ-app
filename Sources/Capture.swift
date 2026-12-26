import SwiftUI
import CoreBluetooth

/// Génération du tableau de bord, reconnue à ses services Bluetooth.
/// Identifiants relevés dans https://github.com/Darthbob/kawa-nav/blob/HEAD/docs/PROTOCOL.md
enum Tableau: String {
    case ancien1 = "2019-2024, type 1"
    case ancien2 = "2019-2024, type 2"
    case ble5 = "récent (BLE5)"
    case inconnu = "non reconnu"

    static let services = ["92FAEC07-C075-4B7C-A6C2-BBD1D1A150F5", "8C541DD9-7FAA-4045-A1B9-749E25DD7114", "5D0994F1-26C6-4AF0-9B30-A691D0F19EE1"].map { CBUUID(string: $0) }

    init(services: [CBUUID]) {
        if services.contains(CBUUID(string: "92FAEC07-C075-4B7C-A6C2-BBD1D1A150F5")) { self = .ble5 }
        else if services.contains(CBUUID(string: "8C541DD9-7FAA-4045-A1B9-749E25DD7114")) { self = .ancien2 }
        else if services.contains(CBUUID(string: "5D0994F1-26C6-4AF0-9B30-A691D0F19EE1")) { self = .ancien1 }
        else { self = .inconnu }
    }
}

/// Un type de trame reçu : combien, la dernière, et quels octets bougent.
struct Flux: Identifiable {
    let id: String
    private(set) var count = 0
    private(set) var last = Data()
    private(set) var moving = Set<Int>()

    init(id: String) { self.id = id }

    mutating func add(_ data: Data) {
        let old = [UInt8](last), new = [UInt8](data)
        if count > 0 { for i in new.indices where i >= old.count || old[i] != new[i] { moving.insert(i) } }
        last = data
        count += 1
    }
}

/// Scanner : tout ce que la moto envoie, en direct, puis une capture guidée à l'arrêt. Il n'envoie rien à la moto : il pose des repères dans le journal.
struct ScannerView: View {
    private struct Step: Identifiable {
        let id: Int, title: String, help: String
    }
    private let steps = [
        Step(id: 1, title: "Contact mis, point mort", help: "Moteur coupé. Ne touche à rien."),
        Step(id: 2, title: "1re engagée", help: "Moteur coupé, embrayage tiré, puis passe la 1re."),
        Step(id: 3, title: "Moteur au ralenti", help: "Au point mort, dehors. Ne touche pas aux gaz."),
        Step(id: 4, title: "3 000 tr/min", help: "Au point mort. Tiens le régime le plus stable possible.")
    ]

    @EnvironmentObject var bike: Bike
    @State private var done = Set<Int>()
    @State private var modes = Set<String>()
    @State private var current: Int?
    @State private var left = 0
    @State private var odometer = ""
    @State private var tripA = ""
    @State private var tripB = ""
    @State private var bars = ""
    @State private var water = ""
    @State private var saved = false
    @State private var file: URL?

    var body: some View {
        List {
            Section {
                LabeledContent("État", value: bike.state)
                if bike.scanning { Radar() }
                if bike.connected == nil {
                    Button(bike.scanning ? "Recherche…" : "Chercher ma moto") { bike.scan() }.disabled(bike.scanning)
                    AppareilsTrouves()
                } else {
                    LabeledContent("Tableau de bord", value: bike.tableau?.rawValue ?? "Recherche…")
                    Button("Déconnecter", role: .destructive) { bike.disconnect() }
                }
                LabeledContent("Trames reçues", value: "\(bike.flux.map(\.count).reduce(0, +))")
            } footer: {
                Text("Moto à l'arrêt, sur la béquille, contact mis, Rideology fermée. L'écoute n'envoie rien.")
            }
            if !bike.flux.isEmpty {
                Section {
                    ForEach(bike.flux) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(f.id, value: "\(f.count)").font(.footnote.bold())
                            Text(colored(f)).font(.caption.monospaced())
                        }
                    }
                } header: { Text("Tout ce que la moto envoie") } footer: { Text("Données brutes. En vert, ce qui a changé depuis la connexion.") }
            }
            Section {
                ForEach(steps) { step in
                    Button { record(step) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(step.title).font(.headline)
                                Text(step.help).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if current == step.id {
                                Text("\(left) s").font(.title3.bold().monospacedDigit()).foregroundStyle(Color.lime)
                            } else if done.contains(step.id) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.lime).accessibilityLabel("Fait")
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                    .disabled(current != nil || bike.connected == nil)
                }
            } header: { Text("1. Les étapes") } footer: { Text("Mets la moto dans l'état demandé, puis touche la ligne et garde cet état 10 secondes.") }
            Section {
                ForEach(["Sport", "Road", "Rain", "Rider"], id: \.self) { mode in
                    Button { bike.readSettings(mode: mode); modes.insert(mode) } label: {
                        HStack {
                            Text("Je suis en \(mode)")
                            Spacer()
                            if modes.contains(mode) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.lime).accessibilityLabel("Fait") }
                        }
                    }.foregroundStyle(.primary).disabled(!bike.live)
                }
            } header: { Text("Modes de conduite") } footer: {
                Text("À l'arrêt, avec « Lire en direct » lancé dans l'onglet Moto. Change de mode au guidon, puis touche la ligne. RouteZ lit les réglages, sans les modifier.")
            }
            Section {
                entry("Compteur (km)", $odometer)
                entry("Trip A (km)", $tripA)
                entry("Trip B (km)", $tripB)
                entry("Jauge (barres)", $bars)
                entry("Eau (°C)", $water)
                Button(saved ? "Valeurs notées" : "Noter ces valeurs") {
                    bike.mark("LU compteur=\(odometer) tripA=\(tripA) tripB=\(tripB) jauge=\(bars) eau=\(water)")
                    saved = true
                }.disabled([odometer, tripA, tripB, bars, water].allSatisfy(\.isEmpty))
            } header: { Text("2. Ce que tu lis sur la moto") } footer: { Text("Laisse vide ce qui n'est pas affiché.") }
            Section {
                Button("Préparer le journal") { file = bike.logFile() }
                if let file { ShareLink("Partager le journal", item: file) }
            } header: { Text("3. Envoyer") } footer: { Text("Le journal peut contenir le numéro de série de la moto. Ne le publie pas.") }
        }
        .navigationTitle("Scanner")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        .sensoryFeedback(.success, trigger: done.count)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func entry(_ label: String, _ text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField("–", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                .onChange(of: text.wrappedValue) { saved = false }
        }
    }

    /// Les octets qui ont déjà changé sont en vert.
    private func colored(_ f: Flux) -> AttributedString {
        var out = AttributedString()
        for (i, byte) in f.last.enumerated() {
            var part = AttributedString(String(format: "%02X ", byte))
            part.foregroundColor = f.moving.contains(i) ? .lime : .secondary
            out += part
        }
        return out
    }

    private func record(_ step: Step) {
        guard current == nil else { return }
        current = step.id
        bike.mark("DÉBUT \(step.title)")
        Task { @MainActor in
            for n in stride(from: 10, to: 0, by: -1) {
                left = n
                try? await Task.sleep(for: .seconds(1))
            }
            bike.mark("FIN \(step.title)")
            done.insert(step.id)
            current = nil
        }
    }
}
