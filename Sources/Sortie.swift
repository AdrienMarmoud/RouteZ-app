import SwiftUI
import MapKit
import Charts

/// Bilan d'une sortie : le tracé coloré selon la vitesse, puis les chiffres, et ceux de la moto si elle était lue.
struct RideDetail: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calme
    let id: UUID
    @State private var points: [Point] = []
    @State private var segments: [Troncon] = []
    @State private var gpx: URL?
    @State private var name = ""
    @State private var confirm = false
    @State private var drawn = 0.0

    private var ride: Ride? { store.book.rides.first { $0.id == id } }

    var body: some View {
        ScrollViewReader { scroll in ScrollView {
            if let ride {
                VStack(spacing: 24) {
                    VStack(spacing: 10) {
                        map
                        EchelleVitesse(top: ride.maxSpeed)
                    }
                    title(ride)
                    figures(ride)
                    if let moto = ride.bike {
                        MoteurSortie(moto: moto)
                        if moto.gears.dropFirst().reduce(0, +) > 0 { RapportsSortie(gears: moto.gears) }
                    } else {
                        Text("Régime, rapports et conso s'ajoutent quand la moto est lue en direct pendant la sortie.")
                            .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    chart("Vitesse", unit: "km/h", height: 130) { AreaMark(x: .value("Heure", $0.time), y: .value("Vitesse", $0.speed)) }
                    chart("Altitude", unit: "m", height: 100, zero: false) { LineMark(x: .value("Heure", $0.time), y: .value("Altitude", $0.alt)) }
                    actions.id("bas")
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .task {
            // Uniquement pour les captures automatiques.
            guard UserDefaults.standard.bool(forKey: "bas") else { return }
            try? await Task.sleep(for: .seconds(4))
            scroll.scrollTo("bas", anchor: .bottom)
        } }
        .background(Color(red: 0.03, green: 0.035, blue: 0.04))
        .navigationTitle(ride?.name ?? "").navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        .onAppear {
            guard let ride else { return }
            points = store.track(id)
            segments = Troncon.cut(points, top: ride.maxSpeed)
            gpx = store.gpx(ride)
            name = ride.name
        }
        .task {
            guard !calme else { drawn = 1; return }
            try? await Task.sleep(for: .seconds(0.4))
            for i in 1...60 {
                drawn = Double(i) / 60
                try? await Task.sleep(for: .seconds(0.03))
            }
            drawn = 1
        }
        .onDisappear(perform: rename)
        .confirmationDialog("Supprimer cette sortie ?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { if let ride { dismiss(); store.delete(ride) } }
        }
    }

    private func title(_ ride: Ride) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(ride.km.formatted(.number.precision(.fractionLength(1))))
                    .font(.system(size: 64, weight: .heavy).width(.condensed).monospacedDigit())
                Text("km").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text(ride.start.formatted(date: .complete, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func figures(_ ride: Ride) -> some View {
        HStack(alignment: .top) {
            Chiffre(value: duration(ride.moving), unit: "", label: "en roulant")
            Chiffre(value: "\(Int(ride.average))", unit: "km/h", label: "moyenne")
            Chiffre(value: "\(Int(ride.maxSpeed))", unit: "km/h", label: "max GPS")
            Chiffre(value: "\(Int(ride.maxLean))°", unit: "", label: "angle estimé")
        }
    }

    // MARK: Carte

    private var map: some View {
        Map {
            // Tracé entier en fond, pour que la carte soit cadrée dès le départ.
            MapPolyline(coordinates: points.map(\.coordinate)).stroke(.white.opacity(0.25), lineWidth: 5)
            ForEach(segments) { s in
                if s.position <= drawn { MapPolyline(coordinates: s.path).stroke(s.color, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)) }
            }
            if let a = points.first, let b = points.last {
                Annotation("Départ", coordinate: a.coordinate) { Circle().fill(.white).frame(width: 12, height: 12).overlay(Circle().stroke(.black, lineWidth: 2)) }
                Annotation("Arrivée", coordinate: b.coordinate) {
                    Image(systemName: "flag.checkered").font(.caption.bold()).foregroundStyle(.black).padding(6).background(.white, in: Circle())
                }
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .frame(height: 320).padding(.horizontal, -16)
    }

    // MARK: Courbes

    private func chart<Mark: ChartContent>(_ title: String, unit: String, height: CGFloat, zero: Bool = true, @ChartContentBuilder mark: @escaping (Point) -> Mark) -> some View {
        let step = max(1, points.count / 300)
        let sampled = points.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        return VStack(alignment: .leading, spacing: 10) {
            Rubrique(title: title, note: unit)
            Chart(sampled, id: \.time) { mark($0).foregroundStyle(Color.lime.opacity(zero ? 0.75 : 1)) }
                .chartYScale(domain: .automatic(includesZero: zero)).frame(height: height)
                .mask(alignment: .leading) {
                    GeometryReader { g in Rectangle().padding(.vertical, -12).frame(width: g.size.width * drawn) }.animation(.linear(duration: 0.05), value: drawn)
                }
        }
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 12) {
            TextField("Nom de la sortie", text: $name).onSubmit(rename).padding(14).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 10) {
                if let gpx { ShareLink(item: gpx) { Text("Exporter en GPX").frame(maxWidth: .infinity) }.buttonStyle(BoutonSombre()) }
                Button("Supprimer", role: .destructive) { confirm = true }.buttonStyle(BoutonSombre(color: .red))
            }
        }
    }

    private func rename() {
        guard !name.isEmpty, let i = store.book.rides.firstIndex(where: { $0.id == id }), store.book.rides[i].name != name else { return }
        store.book.rides[i].name = name
    }
}

/// Du plus lent au plus rapide, par rapport à la vitesse max de la sortie.
private enum Allure {
    static let colors: [Color] = [Color(red: 0.20, green: 0.45, blue: 0.95), Color(red: 0.10, green: 0.72, blue: 0.80), .lime,
                                  Color(red: 1, green: 0.80, blue: 0.10), Color(red: 1, green: 0.50, blue: 0.10), Color(red: 0.95, green: 0.18, blue: 0.15)]
    static func level(_ speed: Double, top: Double) -> Int { min(colors.count - 1, max(0, Int(speed / max(top, 1) * Double(colors.count)))) }
}

/// Morceau du tracé d'une seule couleur.
private struct Troncon: Identifiable {
    let id: Int
    let path: [CLLocationCoordinate2D]
    let color: Color
    /// Place du début dans la sortie, de 0 à 1.
    let position: Double

    static func cut(_ points: [Point], top: Double) -> [Troncon] {
        let step = max(1, points.count / 900)
        var kept = points.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        if let last = points.last, kept.last?.time != last.time { kept.append(last) }
        guard kept.count > 1 else { return [] }
        var all: [Troncon] = [], start = 0, level = Allure.level(kept[1].speed, top: top)
        func close(at end: Int) {
            all.append(Troncon(id: all.count, path: kept[start...end].map(\.coordinate), color: Allure.colors[level], position: Double(start) / Double(kept.count)))
        }
        for i in 1..<kept.count {
            let next = Allure.level(kept[i].speed, top: top)
            // Un morceau garde au moins quelques points : la carte reste légère et lisible.
            guard next != level, i - start >= 4 else { continue }
            close(at: i)
            start = i
            level = next
        }
        if start < kept.count - 1 { close(at: kept.count - 1) }
        return all
    }
}

private struct EchelleVitesse: View {
    let top: Double
    var body: some View {
        HStack(spacing: 8) {
            Text("0")
            HStack(spacing: 2) { ForEach(0..<Allure.colors.count, id: \.self) { Allure.colors[$0] } }.frame(height: 6).clipShape(Capsule())
            Text("\(Int(top)) km/h")
        }
        .font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore).accessibilityLabel("Couleur du tracé selon la vitesse, de 0 à \(Int(top)) kilomètres par heure")
    }
}

private struct Rubrique: View {
    let title: String
    var note = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline)
            Spacer()
            Text(note).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

private struct Chiffre: View {
    let value: String, unit: String, label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.title2.weight(.bold).width(.condensed).monospacedDigit())
                if !unit.isEmpty { Text(unit).font(.caption).foregroundStyle(.secondary) }
            }
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Régime max sur la même échelle que le tableau de bord, puis conso et température.
private struct MoteurSortie: View {
    let moto: RideBike
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Rubrique(title: "Moteur", note: "lu sur la moto")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(moto.maxRpm.formatted()).font(.system(size: 42, weight: .heavy).width(.condensed).monospacedDigit())
                Text("tr/min max").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            HStack(spacing: 2.2) {
                ForEach(0..<60, id: \.self) { i in
                    let on = Double(i) < Double(moto.maxRpm) / 200
                    RoundedRectangle(cornerRadius: 1).fill((i >= 50 ? Color.red : on ? .lime : .white).opacity(on ? 1 : i >= 50 ? 0.3 : 0.12))
                }
            }.frame(height: 16).accessibilityHidden(true)
            HStack(alignment: .top) {
                Chiffre(value: decimal(moto.consumption), unit: "L/100", label: "conso estimée")
                Chiffre(value: moto.consumption == nil ? "–" : decimal(moto.liters), unit: "L", label: "essence estimée")
                Chiffre(value: moto.maxTemperature.map { "\($0)°" } ?? "–", unit: "", label: "moteur max")
            }
        }
    }
    private func decimal(_ v: Double?) -> String { v?.formatted(.number.precision(.fractionLength(1))) ?? "–" }
}

/// Part du temps passée dans chaque rapport.
private struct RapportsSortie: View {
    let gears: [Double]
    var body: some View {
        let used = Array(gears.dropFirst()), total = used.reduce(0, +), top = used.max() ?? 1
        VStack(alignment: .leading, spacing: 12) {
            Rubrique(title: "Rapports", note: "part du temps")
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(used.enumerated()), id: \.offset) { i, seconds in
                    VStack(spacing: 5) {
                        Text("\(Int((seconds / total * 100).rounded())) %").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 5).fill(seconds == top ? Color.lime : .white.opacity(0.28)).frame(height: max(3, 90 * seconds / top))
                        Text("\(i + 1)").font(.title3.weight(.bold).width(.condensed))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Rapport \(i + 1)").accessibilityValue("\(Int((seconds / total * 100).rounded())) pour cent")
                }
            }
        }
    }
}
