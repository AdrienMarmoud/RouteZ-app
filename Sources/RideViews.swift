import SwiftUI
import MapKit
import Charts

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
                ForEach(Array(store.book.rides.enumerated()), id: \.element.id) { i, ride in
                    NavigationLink { RideDetail(id: ride.id) } label: {
                        VStack(alignment: .leading) {
                            Text(ride.name).font(.headline)
                            Text("\(ride.start.formatted(date: .abbreviated, time: .shortened)), \(String(format: "%.1f", ride.km)) km, \(duration(ride.moving))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.cascade(i)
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
    @State private var drawn = 0.0
    @Environment(\.accessibilityReduceMotion) private var calme

    private var ride: Ride? { store.book.rides.first { $0.id == id } }
    private var sampled: [Point] {
        let step = max(1, points.count / 300)
        return points.enumerated().filter { $0.offset % step == 0 }.map(\.element)
    }

    var body: some View {
        List {
            if let ride {
                Section {
                    Map {
                        // Tracé entier en fond, pour que la carte soit cadrée dès le départ.
                        MapPolyline(coordinates: points.map(\.coordinate)).stroke(Color.lime.opacity(drawn < 1 ? 0.25 : 1), lineWidth: 5)
                        if drawn < 1, let head = route.last {
                            MapPolyline(coordinates: route).stroke(Color.lime, lineWidth: 5)
                            Annotation("", coordinate: head) {
                                Image(systemName: "motorcycle.fill").font(.caption).foregroundStyle(.black).padding(7)
                                    .background(Color.lime, in: Circle()).shadow(color: .lime, radius: 8)
                            }
                        }
                    }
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
                        .frame(height: 150).mask(alignment: .leading) { reveal }
                }
                Section("Altitude (m)") {
                    Chart(sampled, id: \.time) { LineMark(x: .value("Heure", $0.time), y: .value("Altitude", $0.alt)) }
                        .chartYScale(domain: .automatic(includesZero: false)).frame(height: 120).mask(alignment: .leading) { reveal }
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

    private var route: [CLLocationCoordinate2D] {
        let s = sampled
        return s.prefix(max(2, Int(Double(s.count) * drawn))).map(\.coordinate)
    }

    private var reveal: some View {
        GeometryReader { g in Rectangle().frame(width: g.size.width * drawn) }.animation(.linear(duration: 0.05), value: drawn)
    }

    private func rename() {
        guard !name.isEmpty, let i = store.book.rides.firstIndex(where: { $0.id == id }), store.book.rides[i].name != name else { return }
        store.book.rides[i].name = name
    }
}
