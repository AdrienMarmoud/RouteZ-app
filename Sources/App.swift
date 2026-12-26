import SwiftUI
import UserNotifications

extension Color { static let lime = Color(red: 0.70, green: 0.88, blue: 0.12) }

@main
struct RouteZApp: App {
    @StateObject private var store = Store()
    @StateObject private var recorder = Recorder()
    @StateObject private var bike = Bike()
    /// Le tableau de bord de la moto (4) s'ouvre en premier.
    @State private var tab = UserDefaults.standard.object(forKey: "onglet") == nil ? 4 : UserDefaults.standard.integer(forKey: "onglet")
    @State private var intro = !UserDefaults.standard.bool(forKey: "sansIntro")

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                Accueil(tab: $tab).tabItem { Label("Moto", systemImage: "motorcycle.fill") }.tag(4)
                RideView().tabItem { Label("Rouler", systemImage: "location.north.fill") }.tag(0)
                HistoryView().tabItem { Label("Sorties", systemImage: "map") }.tag(1)
                CareView().tabItem { Label("Entretien", systemImage: "wrench.and.screwdriver") }.tag(2)
                FuelView().tabItem { Label("Essence", systemImage: "fuelpump") }.tag(3)
            }
            .sensoryFeedback(.selection, trigger: tab)
            .overlay { if intro { Intro { intro = false } } }
            .tint(.lime)
            .preferredColorScheme(.dark)
            .environmentObject(store)
            .environmentObject(recorder)
            .environmentObject(bike)
            .alert("Problème", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
                Button("OK") {}
            } message: { Text(store.problem ?? "") }
            .onReceive(bike.$infos) { store.note($0) }
            .onAppear {
                recorder.follow(bike)
                recorder.onPoint = { [weak moto = bike] in moto?.note(speed: $0, lean: $1) }
                if UserDefaults.standard.bool(forKey: "direct") { bike.demo() } else { bike.resume() }
                if UserDefaults.standard.bool(forKey: "enRoute") { recorder.demo() }
            }
            .task {
                guard !UserDefaults.standard.bool(forKey: "apercu") else { return }
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            }
        }
    }
}

struct Figure: View {
    let value: String, label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold().monospacedDigit())
                .contentTransition(.numericText()).animation(.snappy, value: value)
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
