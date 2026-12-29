import SwiftUI
import Charts

/// Ce qui a été roulé et payé en un mois.
struct Mois: Identifiable, Equatable {
    let start: Date
    var km = 0.0, liters = 0.0, euros = 0.0
    var id: Date { start }
}

extension Book {
    /// Les douze derniers mois, le plus ancien d'abord. Les mois vides y sont aussi.
    func months(until now: Date = Date(), calendar: Calendar = .current) -> [Mois] {
        guard let current = calendar.dateInterval(of: .month, for: now)?.start else { return [] }
        var all = (0..<12).reversed().compactMap { calendar.date(byAdding: .month, value: -$0, to: current) }.map { Mois(start: $0) }
        func index(_ date: Date) -> Int? { all.firstIndex { calendar.isDate($0.start, equalTo: date, toGranularity: .month) } }
        for r in rides { if let i = index(r.start) { all[i].km += r.km } }
        for f in fills { if let i = index(f.date) { all[i].liters += f.liters; all[i].euros += f.price } }
        return all
    }

    /// Moyenne aux 100 km d'un plein complet au suivant. `amount` renvoie nil si la valeur du plein n'est pas connue.
    func perHundred(_ amount: (Fill) -> Double?) -> Double? {
        var previous: Double?, sum = 0.0, total = 0.0, distance = 0.0
        for fill in fills.sorted(by: { $0.km < $1.km }) {
            // Un plein estimé fausserait le calcul : on repart du suivant.
            if fill.estimated == true { previous = nil; sum = 0; continue }
            guard let value = amount(fill) else { previous = fill.full ? fill.km : nil; sum = 0; continue }
            if previous != nil { sum += value }
            guard fill.full else { continue }
            if let p = previous, fill.km > p { total += sum; distance += fill.km - p }
            previous = fill.km
            sum = 0
        }
        return distance > 0 ? total / distance * 100 : nil
    }
}

struct StatsView: View {
    private enum Mesure: String, CaseIterable, Identifiable {
        case km = "Kilomètres", liters = "Litres", euros = "Euros"
        var id: String { rawValue }
        func value(_ m: Mois) -> Double { switch self { case .km: m.km; case .liters: m.liters; case .euros: m.euros } }
        func text(_ v: Double) -> String {
            switch self {
            case .km: "\(v.formatted(.number.precision(.fractionLength(0)))) km"
            case .liters: "\(v.formatted(.number.precision(.fractionLength(0...1)))) L"
            case .euros: "\(v.formatted(.number.precision(.fractionLength(0)))) €"
            }
        }
    }

    @EnvironmentObject var store: Store
    @State private var mesure = Mesure.km
    /// Mois touché sur le graphique, sinon le mois en cours.
    @State private var chosen: Date?

    var body: some View {
        let months = store.book.months()
        let shown = months.first { m in chosen.map { Calendar.current.isDate($0, equalTo: m.start, toGranularity: .month) } ?? false } ?? months.last
        List {
            Section {
                Picker("Mesure", selection: $mesure) { ForEach(Mesure.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                if let shown {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mesure.text(mesure.value(shown))).font(.largeTitle.bold().monospacedDigit())
                            .contentTransition(.numericText()).animation(.snappy, value: mesure.value(shown))
                        Text(name(shown)).font(.subheadline).foregroundStyle(.secondary)
                    }.accessibilityElement(children: .combine)
                }
                chart(months, shown)
            } footer: { Text("Touche une barre pour voir un autre mois.") }

            Section {
                HStack(alignment: .top) {
                    Figure(value: store.book.perHundred { $0.price > 0 ? $0.price : nil }.map { "\($0.formatted(.number.precision(.fractionLength(2)))) €" } ?? "–", label: "d'essence aux 100 km")
                    Figure(value: store.consumption.map { "\($0.formatted(.number.precision(.fractionLength(1)))) L" } ?? "–", label: "aux 100 km")
                }
            } header: { Text("Coût") } footer: {
                Text(store.consumption == nil ? "Ajoute deux pleins complets avec leur prix dans Essence pour calculer le coût."
                     : "Calculé d'un plein complet au suivant. Les pleins estimés n'y comptent pas.")
            }

            Section {
                let used = months.filter { $0.km > 0 || $0.liters > 0 || $0.euros > 0 }
                if used.isEmpty { Text("Tes sorties et tes pleins apparaîtront ici.").foregroundStyle(.secondary) }
                ForEach(used.reversed()) { m in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name(m)).font(.headline)
                        Text("\(Mesure.km.text(m.km)), \(Mesure.liters.text(m.liters)), \(Mesure.euros.text(m.euros))")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Mois par mois") } footer: {
                Text("Kilomètres des sorties enregistrées par RouteZ. Litres et euros des pleins notés dans Essence.")
            }
        }
        .navigationTitle("Statistiques")
        .sensoryFeedback(.selection, trigger: shown?.start)
    }

    private func name(_ m: Mois) -> String { m.start.formatted(.dateTime.month(.wide).year()).capitalized }

    private func chart(_ months: [Mois], _ shown: Mois?) -> some View {
        Chart(months) { m in
            BarMark(x: .value("Mois", m.start, unit: .month), y: .value(mesure.rawValue, mesure.value(m)), width: .ratio(0.6))
                .cornerRadius(4)
                .foregroundStyle(Color.lime.opacity(m == shown ? 1 : 0.45))
                .accessibilityLabel(name(m)).accessibilityValue(mesure.text(mesure.value(m)))
        }
        .chartXSelection(value: Binding(get: { chosen }, set: { if let d = $0 { chosen = d } }))
        .chartXAxis { AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.narrow), centered: true) } }
        .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in AxisGridLine().foregroundStyle(.white.opacity(0.1)); AxisValueLabel() } }
        .frame(height: 190).padding(.vertical, 6)
    }
}
