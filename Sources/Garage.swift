import SwiftUI

/// Ce qu'on affiche quand une pièce est touchée.
struct Piece: Identifiable, Equatable {
    let id: String, name: String, facts: String, plans: [String]
    static func of(_ group: String) -> Piece? {
        switch group {
        case "roueAv": Piece(id: group, name: "Roue avant", facts: "Pneu 120/70 ZR17, 2,5 bar à froid. Deux disques de 300 mm.", plans: ["brake", "brakehose"])
        case "roueAr": Piece(id: group, name: "Roue arrière", facts: "Pneu 180/55 ZR17, 2,9 bar à froid. Écrou d'axe à 110 Nm.", plans: ["brake"])
        case "bras": Piece(id: group, name: "Bras oscillant et chaîne", facts: "Tension de chaîne de 25 à 35 mm.", plans: ["lube", "slack"])
        case "moteur": Piece(id: group, name: "Moteur", facts: "4 cylindres, 948 cm³. Huile 10W-40 JASO MA, bougies NGK CR9EIA-9.", plans: ["oil", "plugs", "air", "valves", "coolant"])
        case "echappement": Piece(id: group, name: "Échappement", facts: "Ligne 4 en 1, silencieux SC-Project en carbone.", plans: [])
        case "reservoir": Piece(id: group, name: "Réservoir", facts: "17 litres.", plans: ["fuelfilter", "fuelhose"])
        case "fourche": Piece(id: group, name: "Fourche et direction", facts: "Fourche inversée de 41 mm.", plans: ["stem", "brake"])
        case "cadre": Piece(id: group, name: "Cadre", facts: "Treillis en acier, vert.", plans: ["check"])
        case "bequille": Piece(id: group, name: "Béquille latérale", facts: "À replier avant de partir. Graisse l'axe et contrôle le ressort.", plans: ["check"])
        case "selle", "arriere": Piece(id: group, name: "Selle et arrière", facts: "Assise à 820 mm d'origine.", plans: ["check"])
        case "ecopeD", "ecopeG": Piece(id: group, name: "Écopes", facts: "Habillage autour du radiateur.", plans: ["coolant"])
        default: nil
        }
    }
}

/// La moto en tête de l'onglet Moto. Un toucher ouvre le garage.
struct MotoHero: View {
    @StateObject private var moto = MotoScene()
    @State private var visible = false
    @State private var garage = false
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            MotoVue(moto: moto, active: visible && !garage && phase == .active) { _ in garage = true }
                .opacity(moto.ready ? 1 : 0).animation(.easeOut(duration: 0.6), value: moto.ready)
            if !moto.ready { LogoAnime(width: 90).frame(maxWidth: .infinity, maxHeight: .infinity) }
            Button { garage = true } label: { Label("Garage 3D", systemImage: "cube.transparent").font(.subheadline.bold()) }
                .buttonStyle(.borderedProminent).foregroundStyle(.black).padding(12)
        }
        .frame(height: 270)
        .overlay(alignment: .topLeading) {
            Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                .font(.footnote.bold()).foregroundStyle(.secondary).padding(12)
        }
        .background(Color("Fond"))
        .onAppear { visible = true; moto.calm = calme }
        .onDisappear { visible = false }
        .task {
            await moto.load()
            if UserDefaults.standard.bool(forKey: "garage") { garage = true }
        }
        .fullScreenCover(isPresented: $garage) { Garage() }
        .accessibilityElement(children: .contain).accessibilityLabel("Modèle 3D de ta Z900")
    }
}

struct Garage: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.scenePhase) private var phase
    @StateObject private var moto = MotoScene()
    @State private var piece: Piece?
    @State private var taps = 0

    var body: some View {
        ZStack {
            Color("Fond").ignoresSafeArea()
            MotoVue(moto: moto, active: phase == .active, free: true) { name in
                withAnimation(.spring(duration: 0.4, bounce: 0.3)) { piece = name.flatMap(Piece.of) }
                taps += 1
            }.ignoresSafeArea()
            if !moto.ready { LogoAnime(width: 130) }
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Ma Z900").font(.largeTitle.bold())
                        Text("Glisse pour tourner, pince pour zoomer, touche une pièce.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).padding(12).background(.ultraThinMaterial, in: Circle()) }
                        .foregroundStyle(.white).accessibilityLabel("Fermer")
                }
                Spacer()
                if let piece { card(piece).transition(.move(edge: .bottom).combined(with: .opacity)) }
                HStack {
                    view("Droite", 0); view("Avant", .pi / 2); view("Gauche", .pi); view("Arrière", -.pi / 2)
                }
                HStack(spacing: 10) {
                    toggle("Rouler", "road.lanes", moto.rolling) { moto.toggleRolling() }
                    toggle("Phares", "headlight.high.beam.fill", moto.lights) { moto.toggleLights() }
                    toggle("Éclaté", "square.stack.3d.up", moto.exploded) { moto.toggleExploded() }
                }
            }.padding()
        }
        .sensoryFeedback(.impact, trigger: taps)
        .onAppear { moto.calm = calme }
        .task {
            await moto.load()
            // Uniquement pour les captures automatiques.
            switch UserDefaults.standard.string(forKey: "scene") {
            case "gauche": moto.idleSpin = false; moto.look(yaw: 2.6, pitch: 0.10)
            case "eclate": moto.idleSpin = false; moto.toggleExploded(); piece = .of("moteur")
            case "roule": moto.idleSpin = false; moto.look(yaw: 2.6, pitch: 0.10); moto.toggleLights(); moto.toggleRolling()
            default: break
            }
        }
    }

    private func view(_ name: String, _ yaw: Float) -> some View {
        Button(name) { moto.look(yaw: yaw, pitch: 0.10); taps += 1 }
            .font(.footnote.bold()).frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(.white.opacity(0.08), in: Capsule()).foregroundStyle(.white)
    }

    private func toggle(_ name: String, _ icon: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { action(); taps += 1 } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3).symbolEffect(.bounce, value: on).frame(height: 24)
                Text(name).font(.footnote.bold())
            }
            .frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(on ? AnyShapeStyle(Color.lime) : AnyShapeStyle(.ultraThinMaterial), in: RoundedRectangle(cornerRadius: 18))
            .foregroundStyle(on ? .black : .white)
        }
        .animation(.spring(duration: 0.35, bounce: 0.4), value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func card(_ p: Piece) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(p.name).font(.title3.bold())
                Spacer()
                Button { withAnimation { piece = nil } } label: { Image(systemName: "xmark.circle.fill") }.foregroundStyle(.secondary).accessibilityLabel("Fermer la fiche")
            }
            Text(p.facts).font(.subheadline).foregroundStyle(.secondary)
            ForEach(Plan.all.filter { p.plans.contains($0.id) }.prefix(3)) { plan in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(plan.name)
                        Spacer()
                        Text(store.due(plan)?.text ?? "À renseigner").foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    }.font(.footnote)
                    if let due = store.due(plan) { Barre(ratio: due.ratio) }
                }
            }
        }
        .padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .id(p.id)
    }
}
