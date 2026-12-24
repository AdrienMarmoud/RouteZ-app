import SwiftUI
import UserNotifications

extension Color { static let lime = Color(red: 0.70, green: 0.88, blue: 0.12) }

@main
struct RouteZApp: App {
    @StateObject private var store = Store()
    @StateObject private var recorder = Recorder()
    @StateObject private var bike = Bike()

    var body: some Scene {
        WindowGroup {
            TabView {
                RideView().tabItem { Label("Rouler", systemImage: "location.north.fill") }
                HistoryView().tabItem { Label("Sorties", systemImage: "map") }
                CareView().tabItem { Label("Entretien", systemImage: "wrench.and.screwdriver") }
                FuelView().tabItem { Label("Essence", systemImage: "fuelpump") }
                BikeView().tabItem { Label("Moto", systemImage: "antenna.radiowaves.left.and.right") }
            }
            .tint(.lime)
            .preferredColorScheme(.dark)
            .environmentObject(store)
            .environmentObject(recorder)
            .environmentObject(bike)
            .alert("Problème", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
                Button("OK") {}
            } message: { Text(store.problem ?? "") }
            .task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        }
    }
}

struct Figure: View {
    let value: String, label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Champ numérique qui accepte la virgule et enregistre à chaque frappe.
struct NumberRow: View {
    let label: String
    @Binding var value: Double
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent(label) {
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($focused)
        }
        .onAppear(perform: show)
        .onChange(of: value) { if !focused { show() } }
        .onChange(of: focused) { if !focused { show() } }
        .onChange(of: text) { _, new in
            guard focused else { return }
            if new.isEmpty { value = 0 } else if let v = Double(new.replacingOccurrences(of: ",", with: ".")), v >= 0 { value = v }
        }
    }

    private func show() {
        text = value == 0 ? "" : value.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }
}

func duration(_ s: Double) -> String {
    let m = Int(s / 60)
    return m >= 60 ? "\(m / 60) h \(String(format: "%02d", m % 60))" : "\(m) min"
}
