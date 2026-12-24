import SwiftUI
import MapKit
import Charts

struct RideView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var recorder: Recorder
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var confirmDiscard = false

    var body: some View {
        VStack(spacing: 16) {
            Map(position: $camera) {
                UserAnnotation()
                if recorder.points.count > 1 {
                    MapPolyline(coordinates: recorder.points.map(\.coordinate)).stroke(Color.lime, lineWidth: 5)
                }
                if !recorder.running, let lat = store.book.parkedLat, let lon = store.book.parkedLon {
                    Marker("Ma moto", systemImage: "parkingsign", coordinate: .init(latitude: lat, longitude: lon))
                }
            }
            VStack(spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(recorder.speed))").font(.system(size: 84, weight: .bold, design: .rounded).monospacedDigit())
                    Text("km/h").foregroundStyle(.secondary)
                    Spacer()
                }
                HStack {
                    Figure(value: String(format: "%.1f", recorder.ride?.km ?? 0), label: "km")
                    Figure(value: duration(recorder.ride?.moving ?? 0), label: "en roulant")
                    Figure(value: "\(Int(abs(recorder.lean)))°", label: "angle estimé")
                }
                if recorder.recovered { Text("Une sortie interrompue a été retrouvée.").font(.footnote) }
                HStack {
                    if recorder.running || recorder.recovered {
                        Button("Terminer") { recorder.finish(into: store) }.buttonStyle(.borderedProminent).foregroundStyle(.black)
                        if recorder.recovered { Button("Reprendre") { recorder.start() }.buttonStyle(.bordered) }
                        Button("Abandonner", role: .destructive) { confirmDiscard = true }.buttonStyle(.bordered)
                    } else {
                        Button { recorder.start() } label: { Text("Démarrer la sortie").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent).foregroundStyle(.black)
                    }
                }.controlSize(.large)
                if !recorder.running, !recorder.recovered, let lat = store.book.parkedLat, let lon = store.book.parkedLon {
                    Button("Retrouver ma moto") {
                        let item = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: lat, longitude: lon)))
                        item.name = "Ma moto"
                        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
                    }
                }
            }.padding([.horizontal, .bottom])
        }
        .confirmationDialog("Supprimer cette sortie ?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { recorder.discard() }
        }
        .alert("Position refusée", isPresented: $recorder.denied) {
            Button("OK") {}
        } message: { Text("Autorise la position pour RouteZ dans Réglages.") }
    }
}

struct HistoryView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            List {
                if store.book.rides.isEmpty {
                    Text("Ta première sortie apparaîtra ici.").foregroundStyle(.secondary)
                } else {
                    HStack {
                        Figure(value: "\(store.book.rides.count)", label: "sorties")
                        Figure(value: "\(Int(store.book.rides.map(\.km).reduce(0, +)))", label: "km")
                        Figure(value: duration(store.book.rides.map(\.moving).reduce(0, +)), label: "en roulant")
                    }
                }
                ForEach(store.book.rides) { ride in
                    NavigationLink { RideDetail(id: ride.id) } label: {
                        VStack(alignment: .leading) {
                            Text(ride.name).font(.headline)
                            Text("\(ride.start.formatted(date: .abbreviated, time: .shortened)), \(String(format: "%.1f", ride.km)) km, \(duration(ride.moving))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }.navigationTitle("Sorties")
        }
    }
}

struct RideDetail: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var points: [Point] = []
    @State private var gpx: URL?
    @State private var name = ""
    @State private var confirm = false

    private var ride: Ride? { store.book.rides.first { $0.id == id } }
    private var sampled: [Point] {
        let step = max(1, points.count / 300)
        return points.enumerated().filter { $0.offset % step == 0 }.map(\.element)
    }

    var body: some View {
        List {
            if let ride {
                Section {
                    Map { MapPolyline(coordinates: points.map(\.coordinate)).stroke(Color.lime, lineWidth: 5) }
                        .frame(height: 280).listRowInsets(EdgeInsets())
                }
                Section {
                    HStack {
                        Figure(value: String(format: "%.1f", ride.km), label: "km")
                        Figure(value: duration(ride.moving), label: "en roulant")
                        Figure(value: "\(Int(ride.average))", label: "km/h moyen")
                    }
                    HStack {
                        Figure(value: "\(Int(ride.maxSpeed))", label: "km/h max")
                        Figure(value: "\(Int(ride.maxLean))°", label: "angle max estimé")
                    }
                }
                Section("Vitesse (km/h)") {
                    Chart(sampled, id: \.time) { LineMark(x: .value("Heure", $0.time), y: .value("Vitesse", $0.speed)) }
                        .frame(height: 150)
                }
                Section("Altitude (m)") {
                    Chart(sampled, id: \.time) { LineMark(x: .value("Heure", $0.time), y: .value("Altitude", $0.alt)) }
                        .chartYScale(domain: .automatic(includesZero: false)).frame(height: 120)
                }
                Section {
                    TextField("Nom", text: $name).onSubmit(rename)
                    if let gpx { ShareLink("Exporter en GPX", item: gpx) }
                    Button("Supprimer", role: .destructive) { confirm = true }
                }
            }
        }
        .navigationTitle(ride?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard let ride else { return }
            points = store.track(id)
            gpx = store.gpx(ride)
            name = ride.name
        }
        .onDisappear(perform: rename)
        .confirmationDialog("Supprimer cette sortie ?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { if let ride { dismiss(); store.delete(ride) } }
        }
    }

    private func rename() {
        guard !name.isEmpty, let i = store.book.rides.firstIndex(where: { $0.id == id }), store.book.rides[i].name != name else { return }
        store.book.rides[i].name = name
    }
}
