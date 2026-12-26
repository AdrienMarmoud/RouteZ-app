import SwiftUI

/// Les infos de la moto en direct, dans la page Connexion et réglages.
struct DirectSection: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var bike: Bike

    var body: some View {
        Section {
            if bike.live {
                Regime(rpm: bike.infos.rpm)
                HStack {
                    Figure(value: bike.infos.odometer.map { $0.formatted() } ?? "–", label: "km au compteur")
                    Figure(value: bike.infos.volts.map { String(format: "%.1f V", $0) } ?? "–", label: "batterie")
                }
                HStack {
                    Figure(value: bike.infos.tripA.map { String(format: "%.1f", $0) } ?? "–", label: "trip A (km)")
                    Figure(value: bike.infos.tripB.map { String(format: "%.1f", $0) } ?? "–", label: "trip B (km)")
                    Figure(value: bike.infos.minutes.map { duration(Double($0) * 60) } ?? "–", label: "temps")
                }
                if let km = bike.infos.odometer, Double(km) != store.book.odometer.rounded(.down) {
                    Button("Recopier le compteur dans Entretien") { store.book.odometer = Double(km) }
                }
                DisclosureGroup("À vérifier avec le tableau de bord") {
                    LabeledContent("Essence", value: bike.infos.fuelBars.map { "\($0) barres sur 6" } ?? "–")
                    LabeledContent("Autonomie", value: bike.infos.range.map { "\($0) km" } ?? "–")
                    LabeledContent("Vitesse moyenne", value: bike.infos.averageSpeed.map { "\($0) km/h" } ?? "–")
                    LabeledContent("Conso moyenne", value: bike.infos.consumption.map { String(format: "%.1f L/100 km", $0) } ?? "–")
                    LabeledContent("Température (valeur brute)", value: bike.infos.rawTemperature.map { "\($0)" } ?? "–")
                }
                Button("Arrêter le direct", role: .destructive) { bike.disconnect() }
            } else {
                Button { bike.startLive() } label: { Label("Lire en direct", systemImage: "gauge.with.dots.needle.67percent").font(.headline) }
                    .disabled(!bike.canRead)
            }
            if let note = bike.liveNote { Text(note).font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("En direct") } footer: {
            Text(bike.live ? "Pour trouver la vitesse, le rapport, les gaz et l'angle : démarre aussi une sortie dans l'onglet Rouler, range le téléphone, roule, puis partage le journal plus bas."
                 : bike.canRead ? "RouteZ demandera à la moto ses infos, comme Rideology. Aucun réglage n'est modifié. Premier essai à l'arrêt, dehors."
                 : "Connecte d'abord ta moto, juste en dessous.")
        }
    }
}

/// Barre de régime, de 0 à 11 000 tr/min.
struct Regime: View {
    let rpm: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(rpm.map { $0.formatted() } ?? "–").font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText()).animation(.snappy, value: rpm)
                Text("tr/min").foregroundStyle(.secondary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule().fill(LinearGradient(colors: [.lime, .yellow, .orange, .red], startPoint: .leading, endPoint: .trailing))
                        .mask(alignment: .leading) { Capsule().frame(width: g.size.width * min(1, Double(rpm ?? 0) / 11_000)) }
                        .animation(.linear(duration: 0.3), value: rpm)
                }
            }.frame(height: 12)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Régime moteur").accessibilityValue("\(rpm ?? 0) tours par minute")
    }
}

/// Appareils trouvés par la recherche : la moto d'abord, le voisinage replié.
struct AppareilsTrouves: View {
    @EnvironmentObject var bike: Bike
    var body: some View {
        ForEach(bike.found.filter(\.isBike)) { f in Button(f.name) { bike.connect(f) }.cascade(0) }
        let others = bike.found.filter { !$0.isBike }
        if !others.isEmpty {
            DisclosureGroup("Autres appareils (\(others.count))") {
                ForEach(others) { f in Button(f.name) { bike.connect(f) } }
            }
        }
    }
}
