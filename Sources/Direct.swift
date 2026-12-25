import SwiftUI

/// Les infos de la moto en direct, dans l'onglet Moto.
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

/// Jauge de la moto dans l'onglet Essence, seulement quand le direct est actif.
struct JaugeMoto: View {
    @EnvironmentObject var bike: Bike
    var body: some View {
        if bike.live, let bars = bike.infos.fuelBars {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text("Jauge de la moto").font(.headline); Spacer(); Text("\(bars) sur 6, à vérifier").foregroundStyle(.secondary) }
                HStack(spacing: 5) {
                    ForEach(0..<6, id: \.self) { i in
                        Capsule().fill(i < bars ? (bars == 1 ? Color.red : .lime) : .white.opacity(0.12)).frame(height: 12)
                    }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Jauge de la moto").accessibilityValue("\(bars) barres sur 6")
        }
    }
}

/// Rappel discret dans l'onglet Rouler, seulement quand le direct est actif.
struct DirectRow: View {
    @EnvironmentObject var bike: Bike
    var body: some View {
        if bike.live {
            HStack {
                Figure(value: bike.infos.rpm.map { $0.formatted() } ?? "–", label: "tr/min")
                Figure(value: bike.infos.volts.map { String(format: "%.1f V", $0) } ?? "–", label: "batterie")
                Figure(value: bike.infos.tripA.map { String(format: "%.1f", $0) } ?? "–", label: "trip A (km)")
            }
        }
    }
}
