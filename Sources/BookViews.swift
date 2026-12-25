import SwiftUI
import UniformTypeIdentifiers

struct CareView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Service?

    var body: some View {
        NavigationStack {
            List {
                Section { NumberRow(label: "Compteur (km)", value: $store.book.odometer) } footer: {
                    Text("Chaque sortie enregistrée s'ajoute au compteur. Recale-le de temps en temps sur celui de la moto.")
                }
                Section("Échéances") {
                    ForEach(Array(Plan.all.sorted { (store.due($0)?.ratio ?? -1) > (store.due($1)?.ratio ?? -1) }.enumerated()), id: \.element.id) { i, plan in
                        Button { editing = Service(task: plan.id, km: store.book.odometer) } label: { row(plan) }
                            .foregroundStyle(.primary).cascade(i)
                    }
                }
                Section("Historique") {
                    ForEach(store.book.services.sorted { $0.date > $1.date }) { s in
                        Button { editing = s } label: {
                            VStack(alignment: .leading) {
                                Text(Plan.all.first { $0.id == s.task }?.name ?? "Autre")
                                Text("\(s.date.formatted(date: .abbreviated, time: .omitted)), \(Int(s.km)) km\(s.note.isEmpty ? "" : ", " + s.note)")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("Entretien")
            .scrollDismissesKeyboard(.immediately)
            .sheet(item: $editing) { ServiceForm(service: $0) }
        }
    }

    @ViewBuilder private func row(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(plan.name)
            if let due = store.due(plan) {
                Barre(ratio: due.ratio)
                Text(due.text).font(.subheadline).foregroundStyle(due.ratio >= 1 ? Color.red : Color.secondary)
            } else {
                Text("À renseigner").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct ServiceForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var service: Service
    private var exists: Bool { store.book.services.contains { $0.id == service.id } }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Opération", selection: $service.task) {
                    ForEach(Plan.all) { Text($0.name).tag($0.id) }
                    Text("Autre").tag("other")
                }
                DatePicker("Date", selection: $service.date, in: ...Date(), displayedComponents: .date)
                NumberRow(label: "Kilométrage", value: $service.km)
                NumberRow(label: "Coût (€)", value: $service.cost)
                TextField("Note", text: $service.note)
                if exists {
                    Button("Supprimer", role: .destructive) { store.book.services.removeAll { $0.id == service.id }; dismiss() }
                }
            }
            .navigationTitle("Entretien").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        var b = store.book
                        b.services.removeAll { $0.id == service.id }
                        b.services.append(service)
                        b.odometer = max(b.odometer, service.km)
                        store.book = b
                        dismiss()
                    }
                }
            }
        }
    }
}

struct FuelView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Fill?

    var body: some View {
        NavigationStack {
            List {
                Reservoir(level: store.tankLevel).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                JaugeMoto()
                HStack {
                    Figure(value: store.consumption.map { String(format: "%.1f", $0) } ?? "–", label: "L/100 km")
                    Figure(value: store.range.map { "\(Int($0))" } ?? "–", label: "km restants estimés")
                    Figure(value: "\(Int(store.book.fills.map(\.price).reduce(0, +))) €", label: "au total")
                }
                if store.book.fills.isEmpty { Text("Il faut deux pleins complets pour calculer la consommation.").foregroundStyle(.secondary) }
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
            .navigationTitle("Essence")
            .scrollDismissesKeyboard(.immediately)
            .toolbar { Button("Ajouter", systemImage: "plus") { editing = Fill(km: store.book.odometer) } }
            .sheet(item: $editing) { FillForm(fill: $0) }
        }
    }
}

struct FillForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var fill: Fill
    private var exists: Bool { store.book.fills.contains { $0.id == fill.id } }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $fill.date, in: ...Date(), displayedComponents: .date)
                NumberRow(label: "Kilométrage", value: $fill.km)
                NumberRow(label: "Litres", value: $fill.liters)
                NumberRow(label: "Prix payé (€)", value: $fill.price)
                Toggle("Réservoir rempli à ras", isOn: $fill.full)
                if exists {
                    Button("Supprimer", role: .destructive) { store.book.fills.removeAll { $0.id == fill.id }; dismiss() }
                }
            }
            .navigationTitle("Plein").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        var b = store.book
                        b.fills.removeAll { $0.id == fill.id }
                        b.fills.append(fill)
                        b.odometer = max(b.odometer, fill.km)
                        store.book = b
                        dismiss()
                    }.disabled(fill.km <= 0 || fill.liters <= 0)
                }
            }
        }
    }
}

struct BikeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var bike: Bike
    @State private var logFile: URL?
    @State private var importing = false

    private let specs = [("Pression avant, à froid", "2,5 bar"), ("Pression arrière, à froid", "2,9 bar"), ("Tension de chaîne", "25 à 35 mm"),
                         ("Écrou d'axe arrière", "110 Nm"), ("Huile", "10W-40 JASO MA"), ("Bougies", "NGK CR9EIA-9")]

    var body: some View {
        NavigationStack {
            List {
                Section { MotoHero().listRowInsets(EdgeInsets()) }
                DirectSection()
                Section {
                    NavigationLink { ScannerView() } label: { Label("Scanner la moto", systemImage: "dot.radiowaves.left.and.right").font(.headline) }
                } footer: { Text("Affiche tout ce que la moto envoie en Bluetooth.") }
                Section {
                    LabeledContent("État", value: bike.state)
                    if bike.scanning { Radar() }
                    if let tableau = bike.tableau { LabeledContent("Tableau de bord", value: tableau.rawValue) }
                    if bike.connected != nil {
                        Button("Déconnecter", role: .destructive) { bike.disconnect() }
                    } else {
                        Button(bike.scanning ? "Recherche…" : "Chercher ma moto") { bike.scan() }.disabled(bike.scanning)
                        ForEach(bike.found) { f in Button(f.name) { bike.connect(f) }.cascade(0) }
                    }
                } header: { Text("Connexion") } footer: {
                    Text("L'appli ne change aucun réglage de la moto. À connecter à l'arrêt, contact mis, Rideology fermée.")
                }
                if !bike.log.isEmpty {
                    Section {
                        ForEach(Array(bike.log.enumerated()), id: \.offset) { Text($0.element).font(.caption.monospaced()) }
                        Button("Préparer le journal") { logFile = bike.logFile() }
                        if let logFile { ShareLink("Partager le journal", item: logFile) }
                        Button("Effacer le journal", role: .destructive) { bike.clearLog(); logFile = nil }
                    } header: { Text("Journal") } footer: { Text("Le journal peut contenir le numéro de série de la moto. Ne le publie pas.") }
                }
                Section {
                    TextField("KTRC, puissance…", text: $store.book.riderNotes, axis: .vertical)
                } header: { Text("Mes réglages Rider") } footer: { Text("Un pense-bête. Les modes se changent au guidon ou dans Rideology.") }
                Section("Fiche Z900 2020-2024") {
                    ForEach(specs, id: \.0) { LabeledContent($0.0, value: $0.1) }
                }
                Section {
                    ShareLink("Exporter le carnet", item: Store.file)
                    Button("Restaurer un carnet") { importing = true }
                } header: { Text("Sauvegarde") } footer: { Text("Contient l'entretien, les pleins et les résumés de sorties, sans les tracés. Restaurer remplace le carnet actuel.") }
            }
            .navigationTitle("Moto")
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result { store.restore(from: url) }
            }
        }
    }
}
