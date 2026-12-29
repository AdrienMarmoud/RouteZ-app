import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var store: Store
    /// Uniquement pour les captures automatiques : numéro de la sortie à ouvrir.
    @State private var opened: UUID?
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
                NavigationLink { StatsView() } label: { Label("Statistiques par mois", systemImage: "chart.bar.fill") }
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
            .navigationDestination(item: $opened) { RideDetail(id: $0) }
            .task {
                guard let text = UserDefaults.standard.string(forKey: "sortie"), let i = Int(text), store.book.rides.indices.contains(i) else { return }
                try? await Task.sleep(for: .seconds(2))
                opened = store.book.rides[i].id
            }
        }
    }
}
