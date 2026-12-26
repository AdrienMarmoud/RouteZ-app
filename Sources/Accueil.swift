import SwiftUI
import SceneKit

/// Première page : le tableau de bord, avec la moto au centre et chaque info reliée à sa pièce.
/// En direct, il montre la moto ; sinon, les dernières valeurs lues, avec leur date.
struct Accueil: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var bike: Bike
    @EnvironmentObject var recorder: Recorder
    @Binding var tab: Int
    @State private var garage = false
    @State private var settings = false
    @State private var visible = false
    /// Contact mis : la barre de régime fait un aller-retour.
    @State private var testing = false
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.scenePhase) private var phase

    private var last: LastInfos? { store.book.lastInfos }
    /// Celle de la moto en direct, sinon celle du GPS.
    private var speed: Double { bike.speed ?? recorder.speed }
    private var rpm: Int { bike.live ? bike.infos.rpm ?? 0 : 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    header.padding(.horizontal, 16)
                    speeds.padding(.horizontal, 16)
                    BarreRegime(part: testing ? 1 : Double(rpm) / 12_000).padding(.horizontal, 16)
                        .animation(testing ? .easeInOut(duration: 0.65) : .smooth(duration: 0.4), value: testing ? -1 : rpm)
                    stage
                    late.padding(.horizontal, 16)
                    trips.padding(.horizontal, 16)
                    BoutonMoto().padding(.horizontal, 16)
                }
                .padding(.bottom, 12)
                .dynamicTypeSize(...DynamicTypeSize.large)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background {
                RadialGradient(colors: [Color(red: 0.20, green: 0.22, blue: 0.25), Color(red: 0.03, green: 0.035, blue: 0.04)],
                               center: .center, startRadius: 0, endRadius: 420).ignoresSafeArea()
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $settings) { BikeView() }
        }
        .fullScreenCover(isPresented: $garage) { Garage() }
        .onAppear {
            visible = true
            recorder.watch(phase == .active)
            if UserDefaults.standard.bool(forKey: "garage") { garage = true }
        }
        .onDisappear { visible = false; recorder.watch(false) }
        .onChange(of: phase) { recorder.watch(visible && phase == .active) }
        .task(id: bike.live) { await contact() }
        .task {
            // Uniquement pour les captures automatiques.
            guard UserDefaults.standard.bool(forKey: "reglages") else { return }
            try? await Task.sleep(for: .seconds(2))
            settings = true
        }
        .sensoryFeedback(.start, trigger: bike.live) { _, on in on }
    }

    private func contact() async {
        guard !calme else { return }
        testing = true
        try? await Task.sleep(for: .seconds(0.75))
        testing = false
    }

    // MARK: Haut de page

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ma Z900").font(.title.weight(.heavy).width(.condensed))
                Text(status).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer()
            round("Garage 3D", "cube.transparent") { garage = true }
            round("Connexion et réglages", "gearshape.fill") { settings = true }
        }
    }

    private var status: String {
        let version = "RouteZ \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")"
        if bike.live { return version + ", moto en direct" }
        guard let last else { return version + ", moto pas encore lue" }
        return version + ", valeurs du \(last.date.formatted(.dateTime.day().month().hour().minute()))"
    }

    private func round(_ name: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.body.bold()).frame(width: 44, height: 44).background(.white.opacity(0.1), in: Circle())
        }.foregroundStyle(.white).accessibilityLabel(name)
    }

    private var speeds: some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text("\(Int(speed))").font(.system(size: 64, weight: .heavy).width(.condensed).monospacedDigit())
                .contentTransition(.numericText(value: speed)).animation(.snappy, value: Int(speed))
            Text(bike.speed == nil ? "km/h GPS" : "km/h").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            if bike.live, bike.infos.gear != nil {
                Text(bike.infos.gearText).font(.system(size: 42, weight: .heavy).width(.condensed).monospacedDigit()).foregroundStyle(Color.lime)
                    .contentTransition(.numericText()).animation(.snappy, value: bike.infos.gear)
                    .accessibilityLabel("Rapport \(bike.infos.gearText)")
                Spacer()
            }
            Text(rpm.formatted()).font(.system(size: 42, weight: .bold).width(.condensed).monospacedDigit())
                .contentTransition(.numericText()).animation(.snappy, value: rpm)
            Text("tr/min").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
        }
        .lineLimit(1).padding(.vertical, -8)
        .accessibilityElement(children: .combine)
    }

    // MARK: La moto et ses repères

    private var odometer: String {
        if bike.live, let km = bike.infos.odometer { return km.formatted() }
        let km = max(last?.odometer ?? 0, Int(store.book.odometer))
        return km > 0 ? km.formatted() : "–"
    }
    private var volts: Double? { bike.live ? bike.infos.volts : last?.volts }
    private var fuelLevel: Double? { store.fuelReading.map { Double($0.bars) / 6 } ?? store.tankLevel }
    private var fuel: String {
        store.fuelReading.map { "\($0.bars) / 6" } ?? fuelLevel.map { "\(Int(($0 * 100).rounded())) %" } ?? "–"
    }
    private func decimal(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) }

    private var stage: some View {
        GeometryReader { g in
            // Plan vu de côté : mètres vers points, le sol à une hauteur fixe.
            let k = g.size.width / MotoProfil.width, ground = g.size.height - 78
            let spot = { (x: Double, y: Double) in CGPoint(x: g.size.width / 2 + x * k, y: ground - y * k) }
            ZStack(alignment: .topLeading) {
                Ellipse().fill(.black.opacity(0.7)).frame(width: g.size.width * 0.94, height: 26).blur(radius: 8)
                    .position(x: g.size.width / 2, y: ground)
                MotoProfil(speed: speed).frame(height: MotoProfil.height * k)
                    .position(x: g.size.width / 2, y: ground - MotoProfil.center * k)
                    .onTapGesture { garage = true }
                    .accessibilityElement().accessibilityLabel("Ta Z900 en 3D").accessibilityAddTraits(.isButton).accessibilityAction { garage = true }

                Repere(name: "Batterie", value: volts.map(decimal) ?? "–", unit: "V", part: spot(-0.55, 0.955), side: .leading, above: true,
                       color: (volts ?? 13) < 12 ? .red : .lime)
                Button { tab = 3 } label: {
                    Repere(name: store.fuelReading == nil && fuelLevel != nil ? "Essence estimée" : "Essence", value: fuel, unit: store.fuelReading == nil ? "" : "barres",
                           part: spot(0.08, 0.955), side: .center, above: true, color: (fuelLevel ?? 1) < 0.2 ? .orange : .lime)
                }.buttonStyle(.plain)
                Repere(name: "Compteur", value: odometer, unit: "km", part: spot(0.61, 0.97), side: .trailing, above: true)

                Repere(name: "Arrière conseillé", value: 2.9.formatted(), unit: "bar", part: spot(-0.737, 0.09), side: .leading, above: false)
                Button { tab = 2 } label: {
                    Repere(name: "Entretien", value: careText, unit: "", part: spot(0.13, 0.18), side: .center, above: false, color: overdue.isEmpty ? .lime : .orange)
                }.buttonStyle(.plain)
                Repere(name: "Avant conseillé", value: 2.5.formatted(), unit: "bar", part: spot(0.73, 0.09), side: .trailing, above: false)
            }
        }
        .frame(height: 376)
    }

    // MARK: Entretien

    /// Rappels programmés dans la moto, puis échéances du carnet.
    private var dues: [(name: String, due: Due, own: Bool)] {
        store.bikeDues.map { (name: $0.name, due: $0.due, own: true) }
            + Plan.all.compactMap { p in store.due(p).map { (name: p.name, due: $0, own: false) } }.sorted { $0.due.ratio > $1.due.ratio }
    }
    private var overdue: [(name: String, due: Due, own: Bool)] { dues.filter { $0.due.ratio >= 1 } }
    private var careText: String { dues.isEmpty ? "–" : overdue.isEmpty ? "à jour" : "\(overdue.count) en retard" }

    @ViewBuilder private var late: some View {
        if !overdue.isEmpty {
            Button { tab = 2 } label: {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(overdue.prefix(2).enumerated()), id: \.offset) { _, item in
                        HStack(spacing: 8) {
                            Image(systemName: item.own ? "exclamationmark.triangle.fill" : "wrench.fill").frame(width: 20)
                            Text("\(item.name) : \(passed(item.due))").lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                        }
                    }
                }.font(.footnote.weight(.semibold)).foregroundStyle(.orange).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }

    /// Une échéance porte parfois des kilomètres et une date : ne garder que ce qui est dépassé.
    private func passed(_ due: Due) -> String {
        let late = due.text.components(separatedBy: " ou ").filter { $0.hasPrefix("dépassé") }
        return late.isEmpty ? due.text : late.joined(separator: " ou ")
    }

    private var trips: some View {
        HStack {
            trip("Trip A", (bike.live ? bike.infos.tripA : last?.tripA).map(decimal), "km", .leading)
            trip("Trip B", (bike.live ? bike.infos.tripB : last?.tripB).map(decimal), "km", .center)
            trip("Temps", (bike.live ? bike.infos.minutes : last?.minutes).map { duration(Double($0) * 60) }, "", .trailing)
        }
        .padding(.top, 8)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.14)).frame(height: 1) }
    }

    private func trip(_ name: String, _ value: String?, _ unit: String, _ side: HorizontalAlignment) -> some View {
        Valeur(name: name, value: value ?? "–", unit: unit, side: side)
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: side, vertical: .center))
    }
}

/// Un nom, un chiffre et son unité.
private struct Valeur: View {
    let name: String, value: String, unit: String, side: HorizontalAlignment
    var color = Color.white
    var body: some View {
        VStack(alignment: side, spacing: -1) {
            Text(name).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.title2.weight(.bold).width(.condensed).monospacedDigit()).foregroundStyle(color)
                    .contentTransition(.numericText()).animation(.snappy, value: value)
                if !unit.isEmpty, value != "–" { Text(unit).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .lineLimit(1).fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// Une valeur au bord de la scène, reliée par un trait à la pièce de la moto.
private struct Repere: View {
    let name: String, value: String, unit: String
    let part: CGPoint
    let side: HorizontalAlignment
    let above: Bool
    var color = Color.lime

    var body: some View {
        GeometryReader { g in
            let from = above ? 50 : g.size.height - 50
            Path { p in p.move(to: CGPoint(x: part.x, y: from)); p.addLine(to: part) }.stroke(color, lineWidth: 1.5)
            Circle().fill(color).frame(width: 8, height: 8).position(part)
            let label = Valeur(name: name, value: value, unit: unit, side: side, color: color == .lime ? .white : color)
            if side == .center {
                label.position(x: part.x, y: above ? 21 : g.size.height - 21)
            } else {
                label.padding(.horizontal, 16)
                    .frame(width: g.size.width, height: g.size.height, alignment: Alignment(horizontal: side, vertical: above ? .top : .bottom))
            }
        }
        .contentShape(Rectangle().size(width: 120, height: 48).offset(x: part.x - 60, y: above ? 0 : 328))
    }
}

/// Barre de régime de 0 à 12 000 tr/min.
private struct BarreRegime: View {
    let part: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                bars(lit: false)
                bars(lit: true).shadow(color: .lime.opacity(0.6), radius: 5)
                    .mask(alignment: .leading) { Rectangle().padding(.vertical, -10).frame(width: g.size.width * min(1, max(0, part))) }
            }
        }
        .frame(height: 16).accessibilityHidden(true)
    }

    private func bars(lit: Bool) -> some View {
        HStack(spacing: 2.2) {
            ForEach(0..<60, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1).fill((i >= 50 ? Color.red : lit ? .lime : .white).opacity(lit ? 1 : i >= 50 ? 0.3 : 0.12))
            }
        }
    }
}

/// La moto en 3D, de profil et immobile. Les roues tournent avec la vitesse.
private struct MotoProfil: View {
    /// Cadre de la vue, en mètres : largeur, hauteur, et hauteur du centre au-dessus du sol.
    static let width = 2.25, height = 1.45, center = 0.64
    let speed: Double
    @StateObject private var moto = MotoScene(small: true)
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.scenePhase) private var phase

    var body: some View {
        MotoVue(moto: moto, active: visible && phase == .active, interactive: false)
            .opacity(moto.ready ? 1 : 0).animation(.easeOut(duration: 0.5), value: moto.ready)
            .contentShape(Rectangle())
            .onAppear {
                visible = true
                moto.calm = calme; moto.idleSpin = false
                moto.yaw = 0; moto.pitch = 0.10; moto.target = SCNVector3(0, Float(Self.center), 0)
                // Champ horizontal de 36 degrés.
                moto.distance = Float(Self.width) / (2 * tan(.pi / 10))
                moto.kmh = Float(speed)
            }
            .onDisappear { visible = false }
            .task { await moto.load() }
            .onChange(of: speed) { moto.kmh = Float(speed) }
    }
}

/// Mène à la lecture en direct en deux appuis : chercher la moto, puis lire. Rien n'est demandé à la moto avant le second.
private struct BoutonMoto: View {
    @EnvironmentObject var bike: Bike
    @EnvironmentObject var recorder: Recorder
    @AppStorage("auto") private var auto = true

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
                ForEach(bike.found.filter(\.isBike)) { f in
                    Button { bike.connect(f) } label: { Label(f.name, systemImage: "motorcycle.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(BoutonSombre())
                }
                if !bike.scanning, !bike.found.isEmpty, !bike.found.contains(where: \.isBike) {
                    hint("\(bike.state). Les autres appareils trouvés sont dans Connexion et réglages.")
                } else if bike.state != "Bluetooth non démarré" { hint(bike.state) }
            }
            if auto, recorder.permission != .authorizedAlways { AutoriserToujours().font(.footnote.weight(.semibold)) }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }
}
