import SwiftUI

/// Première page : le tableau de bord de la moto. En direct, il montre le régime ; sinon, ce que le carnet sait déjà.
struct Accueil: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var bike: Bike
    @Binding var tab: Int
    @State private var garage = false
    @State private var settings = UserDefaults.standard.bool(forKey: "reglages")
    @State private var ignition = 0

    private let sky = Color(red: 0.043, green: 0.047, blue: 0.055)
    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 0) {
                        MotoHero(garage: $garage).frame(height: 300)
                        // Le tableau de bord remonte devant le sol : la moto semble posée dessus.
                        dashboard.padding(.top, -58)
                        Color.clear.frame(height: 1).id("bas")
                    }
                }
                .scrollIndicators(.hidden)
                .task {
                    // Uniquement pour les captures automatiques.
                    guard UserDefaults.standard.bool(forKey: "bas") else { return }
                    try? await Task.sleep(for: .seconds(2))
                    scroll.scrollTo("bas", anchor: .bottom)
                }
            }
            .background(sky)
            .overlay(alignment: .top) { header }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $settings) { BikeView() }
        }
        .onChange(of: bike.live) { _, on in if on { ignition += 1 } }
        .sensoryFeedback(.start, trigger: bike.live) { _, on in on }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ma Z900").font(.title.weight(.heavy).width(.condensed))
                Text("RouteZ \(version)").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            round("Garage 3D", "cube.transparent") { garage = true }
            round("Connexion et réglages", "gearshape.fill") { settings = true }
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 14)
        .background { LinearGradient(colors: [sky, sky.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
    }

    private func round(_ name: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.body.bold()).frame(width: 44, height: 44).background(.white.opacity(0.12), in: Circle())
        }.foregroundStyle(.white).accessibilityLabel(name)
    }

    // MARK: Tableau de bord

    private var dashboard: some View {
        VStack(spacing: 18) {
            mainFigure.padding(.top, 38)
            readings
            BoutonMoto()
            VStack(spacing: 0) {
                care
                separator
                lastRide
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .background {
            Dome().fill(LinearGradient(colors: [Color(white: 0.15), sky], startPoint: .top, endPoint: .center))
                .shadow(color: .black.opacity(0.7), radius: 18, y: -2)
        }
        .overlay(alignment: .top) {
            Cadran(value: Double(bike.live ? bike.infos.rpm ?? 0 : 0), top: 12_000, marks: ["0", "3", "6", "9", "12"], ignition: ignition)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var odometer: String {
        if bike.live, let km = bike.infos.odometer { return km.formatted() }
        return store.book.odometer > 0 ? Int(store.book.odometer).formatted() : "–"
    }

    /// Le régime en direct, sinon le compteur kilométrique.
    private var mainFigure: some View {
        let rpm = bike.infos.rpm.map { $0.formatted() } ?? "–"
        return VStack(spacing: -2) {
            Text(bike.live ? rpm : odometer).font(.system(size: 66, weight: .heavy).width(.condensed).monospacedDigit())
                .contentTransition(.numericText()).animation(.snappy, value: bike.live ? rpm : odometer)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(bike.live ? "tr/min" : "km au compteur").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            if bike.live {
                Label("En direct, \(odometer) km", systemImage: "circle.fill").labelStyle(PointVert())
                    .font(.footnote.weight(.semibold)).padding(.top, 8)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var readings: some View {
        HStack(alignment: .top) {
            fuel
            Spacer(minLength: 8)
            if bike.live {
                Mesure(value: bike.infos.volts.map { String(format: "%.1f V", $0) } ?? "–", label: "batterie", side: .center)
                Spacer(minLength: 8)
                Mesure(value: bike.infos.tripA.map { String(format: "%.1f", $0) } ?? "–", label: "trip A (km)", side: .trailing)
            } else {
                Mesure(value: (store.consumption ?? store.fuelReading?.consumption).map { String(format: "%.1f", $0) } ?? "–", label: "L/100 km", side: .center)
                Spacer(minLength: 8)
                Mesure(value: store.range.map { "\(Int($0))" } ?? "–", label: "km estimés", side: .trailing)
            }
        }
    }

    /// Jauge lue sur la moto, avec sa date si elle n'est pas en direct, sinon estimation depuis le dernier plein.
    private var fuel: some View {
        let read = store.fuelReading
        let level = read.map { Double($0.bars) / 6 } ?? store.tankLevel
        let direct = bike.live && bike.infos.fuelBars != nil
        let label = read.map { direct ? "essence, à vérifier" : "essence, le \($0.date.formatted(.dateTime.day().month(.twoDigits)))" }
            ?? (level == nil ? "essence" : "essence estimée")
        return Button { tab = 3 } label: {
            VStack(alignment: .leading, spacing: 4) {
                Mesure(value: read.map { "\($0.bars) / 6" } ?? level.map { "\(Int(($0 * 100).rounded())) %" } ?? "–", label: label)
                HStack(spacing: 3) {
                    ForEach(0..<6, id: \.self) { i in
                        Capsule().fill(Double(i) < (level ?? 0) * 6 - 0.01 ? (level ?? 0) < 0.2 ? Color.orange : .lime : .white.opacity(0.15))
                    }
                }.frame(width: 96, height: 6).accessibilityHidden(true)
            }
        }.buttonStyle(.plain)
    }

    // MARK: Entretien et sorties

    private var separator: some View { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }

    /// Les rappels programmés dans la moto d'abord, puis les échéances du carnet.
    private var care: some View {
        let own = store.bikeDues
        let noted = Plan.all.compactMap { p in store.due(p).map { (name: p.name, due: $0) } }
            .sorted { $0.due.ratio > $1.due.ratio }.prefix(own.isEmpty ? 2 : 1)
        return row("wrench.and.screwdriver.fill", "Prochain entretien", tab: 2) {
            if own.isEmpty, noted.isEmpty { Text("Note ta dernière vidange pour voir la prochaine.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(own, id: \.name) { deadline($0.name, $0.due, source: "Prévu par la moto, ") }
            ForEach(noted, id: \.name) { deadline($0.name, $0.due, source: "") }
        }
    }

    private func deadline(_ name: String, _ due: Due, source: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.body.weight(.semibold))
            Barre(ratio: due.ratio)
            Text(source + due.text).font(.footnote).foregroundStyle(due.ratio >= 1 ? Color.red : .secondary)
        }
    }

    private var lastRide: some View {
        row("flag.checkered", "Dernière sortie", tab: 1) {
            if let ride = store.book.rides.first {
                HStack(alignment: .firstTextBaseline) {
                    Mesure(value: String(format: "%.1f", ride.km), label: "km")
                    Spacer()
                    Mesure(value: duration(ride.moving), label: "en roulant", side: .center)
                    Spacer()
                    Mesure(value: "\(Int(ride.maxLean))°", label: "angle max estimé", side: .trailing)
                }
                Text(ride.start.formatted(date: .long, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Ta première sortie apparaîtra ici.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func row<Content: View>(_ icon: String, _ title: String, tab target: Int, @ViewBuilder content: () -> Content) -> some View {
        Button { tab = target } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(Color.lime)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
                }
                content()
            }
            .padding(.vertical, 16).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct PointVert: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 8)).foregroundStyle(Color.lime)
            configuration.title.foregroundStyle(.white)
        }
    }
}

/// Mène à la lecture en direct en deux appuis : chercher la moto, puis lire. Rien n'est demandé à la moto avant le second.
private struct BoutonMoto: View {
    @EnvironmentObject var bike: Bike

    var body: some View {
        VStack(spacing: 10) {
            if bike.live {
                if let note = bike.liveNote { hint(note) }
                Button { bike.disconnect() } label: { Text("Arrêter le direct").frame(maxWidth: .infinity) }.buttonStyle(BoutonSombre())
            } else if bike.connected != nil {
                Button { bike.startLive() } label: { Text("Lire en direct").frame(maxWidth: .infinity) }
                    .buttonStyle(BoutonVif()).disabled(!bike.canRead).opacity(bike.canRead ? 1 : 0.4)
                hint(bike.canRead ? "La moto est prête." : bike.state)
            } else {
                Button { bike.scan() } label: { Text(bike.scanning ? "Recherche…" : "Connecter ma moto").frame(maxWidth: .infinity) }
                    .buttonStyle(BoutonVif()).disabled(bike.scanning)
                ForEach(bike.found) { f in
                    Button { bike.connect(f) } label: { Label(f.name, systemImage: "motorcycle.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(BoutonSombre())
                }
                hint(bike.state == "Bluetooth non démarré" ? "À l'arrêt, contact mis, Rideology fermée." : bike.state)
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }
}
