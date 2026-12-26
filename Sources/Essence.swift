import SwiftUI

struct FuelView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var bike: Bike
    @State private var editing: Fill?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    JaugeEssence().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                LireMoto()
                PrixPlein()
                Section {
                    HStack(alignment: .top) {
                        if let c = store.fuelReading?.consumption {
                            Figure(value: String(format: "%.1f", c), label: "L/100 moto")
                        }
                        if let c = store.consumption { Figure(value: String(format: "%.1f", c), label: "L/100 pleins") }
                        if let r = store.fuelReading?.range { Figure(value: "\(r)", label: "km restants, moto, à vérifier") }
                        else if let r = store.range { Figure(value: "\(Int(r))", label: "km restants") }
                        Figure(value: "\(Int(store.book.fills.map(\.price).reduce(0, +))) €", label: "dépensés")
                    }
                } header: { Text("Conso et dépenses") } footer: {
                    if store.consumption == nil { Text("Ajoute deux pleins complets avec + pour calculer la consommation réelle et les kilomètres restants.") }
                }
                if !store.book.fills.isEmpty {
                    Section("Mes pleins") {
                        ForEach(Array(store.book.fills.sorted { $0.km > $1.km }.enumerated()), id: \.element.id) { i, f in
                            Button { editing = f } label: {
                                VStack(alignment: .leading) {
                                    Text("\(String(format: "%.2f", f.liters)) L, \(String(format: "%.2f", f.price)) €")
                                    Text("\(f.date.formatted(date: .abbreviated, time: .omitted)), \(Int(f.km)) km\(f.full ? "" : ", partiel")")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            }.foregroundStyle(.primary).cascade(i)
                        }
                    }
                }
            }
            .listSectionSpacing(18)
            .navigationTitle("Essence")
            .scrollDismissesKeyboard(.immediately)
            .toolbar { Button("Ajouter", systemImage: "plus") { editing = Fill(km: store.book.odometer) } }
            .sheet(item: $editing) { FillForm(fill: $0) }
        }
    }
}

/// Le réservoir : la jauge de la moto si elle a été lue depuis le dernier plein, sinon le calcul de plein à plein.
struct JaugeEssence: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var bike: Bike

    var body: some View {
        if let r = store.fuelReading {
            VStack(spacing: 12) {
                Reservoir(level: Double(r.bars) / 6, value: "\(r.bars) / 6", caption: "barres sur la moto, à vérifier")
                HStack(spacing: 5) {
                    ForEach(0..<6, id: \.self) { i in
                        Capsule().fill(i < r.bars ? (r.bars == 1 ? Color.orange : .lime) : .white.opacity(0.12)).frame(height: 10)
                    }
                }.accessibilityHidden(true)
                Text(when(r)).font(.footnote).foregroundStyle(.secondary)
            }
        } else {
            Reservoir(level: store.tankLevel, value: store.tankLevel.map { "\(Int(($0 * 100).rounded())) %" } ?? "–",
                      caption: store.tankLevel == nil ? "Niveau pas encore lu sur la moto" : "estimé depuis ton dernier plein")
        }
    }

    private func when(_ r: FuelReading) -> String {
        if bike.live, bike.infos.fuelBars != nil { return "En direct de la moto" }
        let km = store.book.rides.filter { $0.end > r.date }.map(\.km).reduce(0, +)
        return "Lu le \(r.date.formatted(date: .abbreviated, time: .shortened))" + (km >= 1 ? ", \(Int(km)) km roulés depuis" : "")
    }
}

/// Même action que « Lire en direct » dans le tableau de bord, sans changer d'onglet.
struct LireMoto: View {
    @EnvironmentObject var bike: Bike
    var body: some View {
        if !bike.live {
            Section {
                if bike.connected == nil {
                    Button(bike.scanning ? "Recherche…" : "Chercher ma moto", systemImage: "dot.radiowaves.left.and.right") { bike.scan() }.disabled(bike.scanning)
                    AppareilsTrouves()
                } else {
                    Button("Lire en direct", systemImage: "gauge.with.dots.needle.67percent") { bike.startLive() }.disabled(!bike.canRead)
                }
            } footer: { Text("Pour lire la jauge : à l'arrêt, contact mis, Rideology fermée. \(bike.state).") }
        } else if let note = bike.liveNote {
            Section { Text(note).foregroundStyle(.secondary) }
        }
    }
}

/// Prix estimé pour remplir le réservoir.
struct PrixPlein: View {
    @EnvironmentObject var store: Store
    @AppStorage("carburant") private var fuel = Carburant.sp95
    /// Prix au litre saisi à la main, 0 pour la moyenne en France.
    @AppStorage("monPrix") private var mine = 0.0
    @AppStorage("tarifs") private var saved = Data()

    private var tarifs: Tarifs? { try? JSONDecoder().decode(Tarifs.self, from: saved) }
    private var price: Double? { mine > 0 ? mine : tarifs?.prices[fuel.rawValue] }

    var body: some View {
        Section {
            if let m = store.missing {
                HStack(alignment: .top) {
                    Figure(value: price.map { m.text(price: $0, unit: "€") } ?? "–", label: "pour remplir")
                    Figure(value: m.text(unit: "L"), label: "à ajouter")
                }
            }
            LabeledContent("Réservoir vide, \(Int(Store.tank)) L", value: price.map { "environ \(Int(($0 * Store.tank).rounded())) €" } ?? "–")
            Picker("Carburant", selection: $fuel) { ForEach(Carburant.allCases) { Text($0.name).tag($0) } }
            NumberRow(label: "Mon prix au litre (€)", value: $mine)
        } header: { Text("Faire le plein") } footer: { Text(source) }
        .task { await refresh() }
    }

    private var source: String {
        let estimate = store.missing == nil ? "" : "Estimation. "
        if mine > 0 { return estimate + "Calculé avec ton prix. Efface-le pour revenir à la moyenne en France." }
        guard let t = tarifs, let p = price else { return "Prix indisponible sans Internet. Tu peux saisir le tien." }
        return estimate + "\(fuel.name) à \(String(format: "%.2f", p)) €/L, moyenne en France le \(t.date.formatted(date: .abbreviated, time: .omitted)). Saisis le prix de ta station pour être plus précis."
    }

    private func refresh() async {
        if let t = tarifs, Date().timeIntervalSince(t.date) < 12 * 3600 { return }
        guard let (data, reply) = try? await URLSession.shared.data(from: Tarifs.url), (reply as? HTTPURLResponse)?.statusCode == 200,
              let t = Tarifs(json: data), let encoded = try? JSONEncoder().encode(t) else { return }
        saved = encoded
    }
}
