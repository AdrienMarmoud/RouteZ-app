import SwiftUI

/// Première page : un combiné de moto. En direct, il montre la moto ; sinon, les dernières valeurs lues.
struct Accueil: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var bike: Bike
    @EnvironmentObject var recorder: Recorder
    @Binding var tab: Int
    @State private var garage = false
    @State private var settings = UserDefaults.standard.bool(forKey: "reglages")
    @State private var visible = false
    /// Contact mis : l'aiguille fait un aller-retour et tous les voyants s'allument.
    @State private var testing = false
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.scenePhase) private var phase

    private var last: LastInfos? { store.book.lastInfos }
    private var rpm: Double { bike.live ? Double(bike.infos.rpm ?? 0) : 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    header
                    lamps
                    CompteTours(rpm: testing ? CompteTours.top : rpm, speed: recorder.speed, odometer: odometer)
                        .animation(testing ? .easeInOut(duration: 0.65) : .smooth(duration: 0.4), value: testing ? -1 : rpm)
                    instruments
                    reminder
                    BoutonMoto()
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
                .dynamicTypeSize(...DynamicTypeSize.large)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color(red: 0.03, green: 0.035, blue: 0.04))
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
        .sensoryFeedback(.start, trigger: bike.live) { _, on in on }
    }

    private func contact() async {
        guard !calme else { return }
        testing = true
        try? await Task.sleep(for: .seconds(0.75))
        testing = false
    }

    private var odometer: String {
        if bike.live, let km = bike.infos.odometer { return km.formatted() }
        let km = max(last?.odometer ?? 0, Int(store.book.odometer))
        return km > 0 ? km.formatted() : "–"
    }

    // MARK: En-tête et voyants

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ma Z900").font(.title.weight(.heavy).width(.condensed))
                Text(status).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer()
            round("Garage 3D", "cube.transparent") { garage = true }
            round("Connexion et réglages", "gearshape.fill") { settings = true }
        }.padding(.top, 4)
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

    private var lamps: some View {
        HStack {
            Voyant(name: "essence", icon: "fuelpump.fill", color: .orange, on: testing || (fuelLevel ?? 1) < 0.2)
            Voyant(name: "batterie", icon: "minus.plus.batteryblock.fill", color: .red, on: testing || (volts ?? 13) < 12)
            Voyant(name: "entretien", icon: "wrench.fill", color: .orange, on: testing || (nextDue?.due.ratio ?? 0) >= 1)
            Voyant(name: "moto", icon: "dot.radiowaves.left.and.right", color: .lime, on: testing || bike.live)
            Voyant(name: "GPS", icon: "location.fill", color: .lime, on: testing || recorder.located)
        }
    }

    // MARK: Petits cadrans et trips

    private var volts: Double? { bike.live ? bike.infos.volts : last?.volts }
    private var fuelLevel: Double? { store.fuelReading.map { Double($0.bars) / 6 } ?? store.tankLevel }

    private var instruments: some View {
        HStack(spacing: 14) {
            Button { tab = 3 } label: {
                PetitCadran(name: "essence", value: store.fuelReading.map { "\($0.bars)/6" } ?? fuelLevel.map { "\(Int(($0 * 100).rounded()))%" } ?? "–",
                            part: fuelLevel ?? 0, segments: 6, low: "E", high: "F", color: (fuelLevel ?? 1) < 0.2 ? .orange : .lime)
            }.buttonStyle(.plain)
            VStack(spacing: 0) {
                trip("TRIP A", (bike.live ? bike.infos.tripA : last?.tripA).map(decimal))
                line
                trip("TRIP B", (bike.live ? bike.infos.tripB : last?.tripB).map(decimal))
                line
                trip("TEMPS", (bike.live ? bike.infos.minutes : last?.minutes).map { duration(Double($0) * 60) })
            }
            PetitCadran(name: "volts", value: volts.map(decimal) ?? "–", part: ((volts ?? 11) - 11) / 5, segments: 12, low: "11", high: "16",
                        color: (volts ?? 13) < 12 ? .red : .lime)
        }
    }

    private func decimal(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) }
    private var line: some View { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }

    private func trip(_ name: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(name).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Text(value ?? "–").font(.title3.weight(.bold).width(.condensed).monospacedDigit())
        }
        .lineLimit(1).minimumScaleFactor(0.7).padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    // MARK: Entretien

    /// L'échéance la plus pressée, entre les rappels de la moto et le carnet.
    private var nextDue: (name: String, due: Due, own: Bool)? {
        let own = store.bikeDues.map { (name: $0.name, due: $0.due, own: true) }
        let noted = Plan.all.compactMap { p in store.due(p).map { (name: p.name, due: $0, own: false) } }
        return (own + noted).max { $0.due.ratio < $1.due.ratio }
    }

    @ViewBuilder private var reminder: some View {
        if let next = nextDue {
            let late = next.due.ratio >= 1
            Button { tab = 2 } label: {
                HStack(spacing: 12) {
                    Image(systemName: late ? "exclamationmark.triangle.fill" : "wrench.fill").font(.title3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(next.name) : \(next.due.text)").font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                        if next.own { Text("Rappel programmé dans la moto").font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
                }
                .foregroundStyle(late ? Color.orange : .white).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
}

/// Témoin du tableau de bord : éteint, il reste gravé en gris.
private struct Voyant: View {
    let name: String, icon: String, color: Color, on: Bool
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).frame(height: 24)
                .foregroundStyle(on ? color : .white.opacity(0.16)).shadow(color: on ? color.opacity(0.8) : .clear, radius: 7)
            Text(name).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(on ? 0.9 : 0.4))
        }
        .frame(maxWidth: .infinity).animation(.easeOut(duration: 0.2), value: on)
        .accessibilityElement(children: .ignore).accessibilityLabel("Voyant \(name)").accessibilityValue(on ? "allumé" : "éteint")
    }
}

/// Fond d'instrument : cerclage en métal et face sombre.
private struct Boitier: View {
    let ring: CGFloat
    var body: some View {
        Circle().fill(LinearGradient(colors: [Color(white: 0.52), Color(white: 0.14), Color(white: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing))
        Circle().fill(RadialGradient(colors: [Color(white: 0.12), Color(white: 0.05)], center: .center, startRadius: 20, endRadius: 180)).padding(ring)
    }
}

/// Grand compte-tours à aiguille, vitesse au centre et compteur kilométrique en bas.
private struct CompteTours: View {
    static let top = 12_000.0
    let rpm: Double, speed: Double, odometer: String
    private static let red = 10

    var body: some View {
        GeometryReader { g in
            let u = g.size.width / 356, part = min(1, max(0, rpm / Self.top))
            ZStack {
                Boitier(ring: 5 * u)
                arc(0, 1).stroke(.white.opacity(0.14), lineWidth: 8 * u).padding(16 * u)
                arc(Double(Self.red) / 12, 1).stroke(.red, lineWidth: 8 * u).padding(16 * u)
                arc(0, part).stroke(Color.lime, lineWidth: 8 * u).padding(16 * u).shadow(color: .lime.opacity(0.7), radius: 6)
                graduations(u)
                Text("x1000 tr/min").font(.system(size: 11 * u, weight: .semibold)).foregroundStyle(.secondary).offset(y: -87 * u)
                Aiguille().fill(Color.lime).frame(width: 9 * u, height: 84 * u).offset(y: -110 * u)
                    .rotationEffect(.degrees(-135 + 270 * part)).shadow(color: .lime.opacity(0.8), radius: 6)
                Circle().fill(Color(white: 0.04)).overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 2)).frame(width: 148 * u)
                VStack(spacing: -8 * u) {
                    Text("\(Int(speed))").font(.system(size: 80 * u, weight: .heavy).width(.condensed).monospacedDigit())
                        .contentTransition(.numericText(value: speed)).animation(.snappy, value: Int(speed)).lineLimit(1)
                    Text("km/h GPS").font(.system(size: 13 * u, weight: .semibold)).foregroundStyle(.secondary)
                }
                VStack(spacing: -1) {
                    Text(odometer).font(.system(size: 22 * u, weight: .bold).width(.condensed).monospacedDigit())
                    Text("km au compteur").font(.system(size: 10.5 * u, weight: .semibold)).foregroundStyle(.secondary)
                }
                .frame(width: 124 * u, height: 46 * u)
                .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.14)))
                .offset(y: 127 * u)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore).accessibilityLabel("Compte-tours")
        .accessibilityValue("\(Int(rpm)) tours par minute, \(Int(speed)) kilomètres par heure au GPS, \(odometer) kilomètres au compteur")
    }

    /// Arc du cadran, de 0 à 1, ouvert vers le bas.
    private func arc(_ from: Double, _ to: Double) -> some Shape { Circle().trim(from: from * 0.75, to: to * 0.75).rotation(.degrees(135)) }

    private func graduations(_ u: CGFloat) -> some View {
        Canvas { g, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            func point(_ r: CGFloat, _ v: Double) -> CGPoint {
                let a = (135 + 270 * v / 12) * .pi / 180
                return CGPoint(x: c.x + r * u * cos(a), y: c.y + r * u * sin(a))
            }
            for i in 0...60 {
                let v = Double(i) / 5, major = i % 5 == 0, hot = v >= Double(Self.red)
                var p = Path()
                p.move(to: point(155, v)); p.addLine(to: point(major ? 140 : 148, v))
                g.stroke(p, with: .color(hot ? .red : .white.opacity(major ? 1 : 0.5)), lineWidth: (major ? 3 : 1.3) * u)
                if major {
                    g.draw(Text("\(i / 5)").font(.system(size: 24 * u, weight: .bold).width(.condensed)).foregroundStyle(hot ? Color.red : .white), at: point(122, v))
                }
            }
        }
    }
}

private struct Aiguille: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Jauge ronde à segments, pour l'essence et la batterie.
private struct PetitCadran: View {
    let name: String, value: String, part: Double, segments: Int, low: String, high: String, color: Color

    var body: some View {
        ZStack {
            Boitier(ring: 3)
            ForEach(0..<segments, id: \.self) { i in
                let step = 240.0 / Double(segments), on = (Double(i) + 0.5) / Double(segments) < part
                Circle().trim(from: 0, to: (step - 4) / 360).rotation(.degrees(150 + Double(i) * step + 2))
                    .stroke(on ? color : .white.opacity(0.14), lineWidth: 8).padding(12)
            }
            VStack(spacing: -1) {
                Text(value).font(.system(size: 25, weight: .heavy).width(.condensed).monospacedDigit())
                Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            }.offset(y: 2)
            HStack { Text(low); Spacer(); Text(high) }
                .font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.8)).frame(width: 62).offset(y: 38)
        }
        .frame(width: 114, height: 114)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(value)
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
                if bike.state != "Bluetooth non démarré" { hint(bike.state) }
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }
}
