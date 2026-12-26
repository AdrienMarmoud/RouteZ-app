import SwiftUI
import MapKit

/// Onglet Rouler : la carte derrière, et un tableau de bord en dôme dont le bord est le compteur.
struct RideView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var recorder: Recorder
    @EnvironmentObject var bike: Bike
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var confirmDiscard = false
    @State private var ignition = 0
    @State private var finished: Ride?
    @State private var panel = CGSize.zero

    private var parked: CLLocationCoordinate2D? {
        guard !recorder.running, let lat = store.book.parkedLat, let lon = store.book.parkedLon else { return nil }
        return .init(latitude: lat, longitude: lon)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            map
            dashboard.onGeometryChange(for: CGSize.self) { $0.size } action: { panel = $0 }
        }
        .background(Self.fond)
        .overlay(alignment: .topTrailing) {
            if !recorder.recovered, let parked { findButton(parked).padding(.trailing, 16).padding(.top, 8) }
        }
        .sensoryFeedback(.start, trigger: recorder.running) { _, on in on }
        .overlay { if let ride = finished { Bilan(ride: ride) { withAnimation { finished = nil } }.transition(.opacity) } }
        .confirmationDialog("Supprimer cette sortie ?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { recorder.discard() }
        }
        .alert("Position refusée", isPresented: $recorder.denied) {
            Button("OK") {}
        } message: { Text("Autorise la position pour RouteZ dans Réglages.") }
    }

    // MARK: Carte

    /// Opaque : la carte continue derrière le tableau de bord.
    private static let fond = Color(red: 0.043, green: 0.047, blue: 0.055)

    private var map: some View {
        Map(position: $camera) {
            UserAnnotation()
            if recorder.points.count > 1 {
                MapPolyline(coordinates: recorder.points.map(\.coordinate)).stroke(Color.lime, lineWidth: 5)
            }
            if let parked { Marker("Ma moto", systemImage: "parkingsign", coordinate: parked).tint(Color.lime) }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .including([.gasStation])))
        // La position et la mention légale restent dans la partie visible, au-dessus du tableau de bord.
        .safeAreaPadding(.bottom, max(0, panel.height - 12))
        .overlay(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 120).ignoresSafeArea().allowsHitTesting(false)
        }
    }

    private func findButton(_ place: CLLocationCoordinate2D) -> some View {
        Button {
            let item = MKMapItem(placemark: MKPlacemark(coordinate: place))
            item.name = "Ma moto"
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
        } label: {
            Label("Retrouver ma moto", systemImage: "figure.walk").font(.subheadline.bold())
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(.regularMaterial, in: Capsule())
        }.foregroundStyle(.white)
    }

    // MARK: Tableau de bord

    /// Celle de la moto en direct, sinon celle du GPS.
    private var speed: Double { bike.speed ?? recorder.speed }

    private var dashboard: some View {
        VStack(spacing: 10) {
            VStack(spacing: -8) {
                Text("\(Int(speed))").font(.system(size: 88, weight: .heavy).width(.condensed).monospacedDigit())
                    .contentTransition(.numericText(value: speed)).animation(.snappy, value: Int(speed))
                Text("km/h").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
            .padding(.top, 34)
            .accessibilityElement(children: .ignore).accessibilityLabel("Vitesse")
            .accessibilityValue("\(Int(speed)) kilomètres par heure")
            cockpit
            if bike.live { live }
            if recorder.recovered { Text("Une sortie interrompue a été retrouvée.").font(.footnote).foregroundStyle(.secondary) }
            actions
        }
        .padding(.horizontal, 16).padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background {
            Dome().fill(LinearGradient(colors: [Color(white: 0.15), Self.fond], startPoint: .top, endPoint: .center))
                .shadow(color: .black.opacity(0.7), radius: 18, y: -2)
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) { Cadran(speed: speed, ignition: ignition) }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// La moto au centre, qui penche, et les chiffres de la sortie de chaque côté.
    private var cockpit: some View {
        ZStack {
            Route(speed: speed)
            MotoPenchee(lean: recorder.lean, speed: speed)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 18) {
                    Mesure(value: String(format: "%.1f", recorder.ride?.km ?? 0), label: "km")
                    Mesure(value: duration(recorder.ride?.moving ?? 0), label: "en roulant")
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 18) {
                    Mesure(value: "\(Int(abs(recorder.lean)))°", label: "angle estimé", side: .trailing)
                    Mesure(value: "\(Int(recorder.ride?.maxLean ?? 0))°", label: "angle max", side: .trailing)
                }
            }
        }
        .frame(height: bike.live || recorder.recovered ? 164 : 196)
    }

    /// Infos de la moto, seulement quand le direct est actif.
    private var live: some View {
        HStack {
            Mesure(value: bike.infos.gearText, label: "rapport")
            Spacer()
            Mesure(value: bike.infos.rpm.map { $0.formatted() } ?? "–", label: "tr/min")
            Spacer()
            Mesure(value: bike.infos.volts.map { String(format: "%.1f V", $0) } ?? "–", label: "batterie", side: .center)
            Spacer()
            Mesure(value: bike.infos.tripA.map { String(format: "%.1f", $0) } ?? "–", label: "trip A (km)", side: .trailing)
        }
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if recorder.running || recorder.recovered {
                Button {
                    let before = store.book.rides.count
                    recorder.finish(into: store)
                    if store.book.rides.count > before { finished = store.book.rides.first }
                } label: { Text("Terminer").frame(maxWidth: .infinity) }.buttonStyle(BoutonVif())
                if recorder.recovered { Button("Reprendre") { recorder.start() }.buttonStyle(BoutonSombre()) }
                Button("Abandonner", role: .destructive) { confirmDiscard = true }.buttonStyle(BoutonSombre(color: .red))
            } else {
                Button { ignition += 1; recorder.start() } label: { Text("Démarrer la sortie").frame(maxWidth: .infinity) }
                    .buttonStyle(BoutonVif())
            }
        }
        .lineLimit(1).minimumScaleFactor(0.75)
        .animation(.spring(duration: 0.45, bounce: 0.3), value: recorder.running)
    }
}

/// Chiffre et légende, alignés à gauche, au centre ou à droite.
private struct Mesure: View {
    let value: String, label: String
    var side: HorizontalAlignment = .leading
    var body: some View {
        VStack(alignment: side, spacing: 0) {
            Text(value).font(.title.weight(.bold).width(.condensed).monospacedDigit())
                .contentTransition(.numericText()).animation(.snappy, value: value)
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.8), radius: 4)
        .accessibilityElement(children: .combine)
    }
}

/// Bouton secondaire, de la même hauteur que BoutonVif.
struct BoutonSombre: ButtonStyle {
    var color = Color.white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(color)
            .padding(.vertical, 15).padding(.horizontal, 16)
            .background(.white.opacity(configuration.isPressed ? 0.2 : 0.1), in: Capsule())
    }
}

/// Fond du tableau de bord : le haut est un arc de cercle aussi large que l'écran.
private struct Dome: Shape {
    static func radius(_ width: CGFloat) -> CGFloat { width * 0.68 }
    /// Hauteur de l'arc entre le bord de l'écran et le sommet.
    static func rise(_ width: CGFloat) -> CGFloat {
        let r = radius(width)
        return r - (r * r - width * width / 4).squareRoot()
    }
    func path(in r: CGRect) -> Path {
        let radius = Self.radius(r.width), half = Double(asin(r.width / 2 / max(radius, 1)))
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + Self.rise(r.width)))
        p.addArc(center: CGPoint(x: r.midX, y: r.minY + radius), radius: radius,
                 startAngle: .radians(-.pi / 2 - half), endAngle: .radians(-.pi / 2 + half), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Compteur de 0 à 240 km/h le long du dôme. L'arc balaie jusqu'au bout à l'allumage, comme sur la moto.
private struct Cadran: View {
    let speed: Double
    let ignition: Int
    @State private var sweep = 0.0
    @Environment(\.accessibilityReduceMotion) private var calme
    private let top = 240.0, span = 84.0, inset: CGFloat = 13

    var body: some View {
        let f = max(sweep, min(1, speed / top))
        GeometryReader { g in
            let radius = Dome.radius(g.size.width)
            ZStack {
                arc(1).stroke(.white.opacity(0.13), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                arc(f).stroke(AngularGradient(stops: [.init(color: .lime, location: 0), .init(color: .lime, location: 0.5),
                                                      .init(color: .orange, location: 0.75), .init(color: .red, location: 1)],
                                              center: .center, startAngle: .degrees(-10), endAngle: .degrees(span + 10)),
                              style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .shadow(color: .lime.opacity(0.5), radius: 7)
                    .opacity(f > 0.002 ? 1 : 0)
            }
            .rotationEffect(.degrees(-90 - span / 2))
            .padding(inset)
            .overlay {
                ForEach(0..<13) { i in
                    let part = Double(i) / 12, major = i % 3 == 0
                    VStack(spacing: 3) {
                        Capsule().fill(.white.opacity(part <= f ? 0.95 : 0.35)).frame(width: 2, height: major ? 9 : 5)
                        if major { Text("\(i * 20)").font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(part <= f ? 0.95 : 0.55)) }
                    }
                    .frame(height: 30, alignment: .top)
                    .offset(y: -radius + inset + 24)
                    .rotationEffect(.degrees((part - 0.5) * span))
                }
            }
            .frame(width: radius * 2, height: radius * 2)
            .position(x: g.size.width / 2, y: radius)
            .animation(.smooth(duration: 0.6), value: speed)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: ignition) {
            guard !calme else { return }
            withAnimation(.easeInOut(duration: 0.65)) { sweep = 1 }
            try? await Task.sleep(for: .seconds(0.7))
            withAnimation(.easeInOut(duration: 0.65)) { sweep = 0 }
        }
    }

    private func arc(_ f: Double) -> some Shape { Circle().trim(from: 0, to: span / 360 * f) }
}

/// Route en perspective sous la moto. Les traits des bords défilent avec la vitesse.
private struct Route: View {
    let speed: Double
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calme || speed < 3)) { t in
            Canvas { g, size in
                let run = speed < 3 ? 0 : t.date.timeIntervalSince(start) * min(speed, 130) / 40
                // La route part de l'horizon (profondeur 0) et arrive au bas de la vue (profondeur 1).
                func point(_ side: Double, _ depth: Double) -> CGPoint {
                    CGPoint(x: size.width / 2 + side * (10 + 120 * depth), y: size.height * (0.42 + 0.58 * depth))
                }
                func band(_ side: Double, _ from: Double, _ to: Double, _ width: Double) -> Path {
                    var p = Path()
                    p.move(to: point(side - width, from)); p.addLine(to: point(side + width, from))
                    p.addLine(to: point(side + width, to)); p.addLine(to: point(side - width, to))
                    p.closeSubpath()
                    return p
                }
                g.fill(band(0, 0, 1, 1), with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.08), .clear]),
                                                              startPoint: point(0, 0), endPoint: point(0, 1)))
                let fade = Gradient(stops: [.init(color: .clear, location: 0), .init(color: .lime, location: 0.75), .init(color: .clear, location: 1)])
                let shade = GraphicsContext.Shading.linearGradient(fade, startPoint: point(0, 0), endPoint: point(0, 1))
                for side in [-1.0, 1.0] {
                    var line = g
                    line.opacity = 0.4
                    line.fill(band(side, 0, 1, 0.015), with: shade)
                    guard speed >= 3 else { continue }
                    for i in 0..<6 {
                        // Au carré : les traits s'écartent et accélèrent en approchant.
                        let a = (Double(i) + run.truncatingRemainder(dividingBy: 1)) / 6, b = min(1, a + 0.08)
                        g.fill(band(side, a * a, b * b, 0.03), with: shade)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
