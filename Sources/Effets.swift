import SwiftUI

/// Arrivée en cascade, une seule fois par affichage.
private struct Appear: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calme
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(x: shown || calme ? 0 : 40)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(duration: 0.5, bounce: 0.25).delay(calme ? 0 : Double(min(index, 10)) * 0.05)) { shown = true }
            }
    }
}

extension View {
    func cascade(_ index: Int) -> some View { modifier(Appear(index: index)) }
}

/// Bouton principal : reflet qui passe et enfoncement au toucher.
struct BoutonVif: ButtonStyle {
    var color = Color.lime
    @Environment(\.accessibilityReduceMotion) private var calme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline).foregroundStyle(.black)
            .padding(.vertical, 15).padding(.horizontal, 20)
            .background {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: calme)) { t in
                    let p = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) / 0.9
                    GeometryReader { g in
                        color
                        if !calme {
                            LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 70).rotationEffect(.degrees(20)).scaleEffect(y: 2)
                                .offset(x: -90 + min(p, 1) * (g.size.width + 180))
                        }
                    }
                }
            }
            .clipShape(Capsule())
            .shadow(color: color.opacity(0.35), radius: configuration.isPressed ? 4 : 14)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.5), value: configuration.isPressed)
    }
}

/// Compteur : l'arc balaie jusqu'au bout à l'allumage, comme sur la moto.
struct Compteur: View {
    let speed: Double
    let ignition: Int
    @State private var sweep = 0.0
    @Environment(\.accessibilityReduceMotion) private var calme
    private let top = 240.0

    var body: some View {
        let f = max(sweep, min(1, speed / top))
        ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(.white.opacity(0.10), style: StrokeStyle(lineWidth: 12, lineCap: .round))
            Circle().trim(from: 0, to: 0.75 * f)
                .stroke(AngularGradient(colors: [.lime, .lime, .yellow, .orange, .red], center: .center, startAngle: .zero, endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .shadow(color: .lime.opacity(0.6), radius: 8)
                .opacity(f > 0.002 ? 1 : 0)
            ForEach(0..<13) { i in
                Capsule().fill(.white.opacity(Double(i) / 12 <= f ? 0.9 : 0.25)).frame(width: 2, height: i % 3 == 0 ? 9 : 5)
                    .offset(y: -62).rotationEffect(.degrees(90 + Double(i) / 12 * 270))
            }
        }
        .rotationEffect(.degrees(135))
        .animation(.smooth(duration: 0.6), value: speed)
        .overlay {
            VStack(spacing: -4) {
                Text("\(Int(speed))").font(.system(size: 54, weight: .bold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: speed)).animation(.snappy, value: Int(speed))
                    .minimumScaleFactor(0.6).lineLimit(1)
                Text("km/h").font(.footnote).foregroundStyle(.secondary)
            }.frame(width: 104)
        }
        .frame(width: 158, height: 158)
        .accessibilityElement(children: .ignore).accessibilityLabel("Vitesse").accessibilityValue("\(Int(speed)) kilomètres par heure")
        .task(id: ignition) {
            guard !calme else { return }
            withAnimation(.easeInOut(duration: 0.65)) { sweep = 1 }
            try? await Task.sleep(for: .seconds(0.7))
            withAnimation(.easeInOut(duration: 0.65)) { sweep = 0 }
        }
    }
}

/// Barre d'échéance qui se remplit, et qui bat quand c'est dépassé.
struct Barre: View {
    let ratio: Double
    @State private var shown = 0.0
    @State private var beat = false
    @Environment(\.accessibilityReduceMotion) private var calme
    private var color: Color { ratio >= 1 ? .red : ratio > 0.8 ? .orange : .lime }

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.10))
                Capsule().fill(color.gradient).frame(width: max(6, g.size.width * shown)).shadow(color: color.opacity(0.7), radius: beat ? 7 : 1)
            }
        }
        .frame(height: 6)
        .onAppear {
            withAnimation(.spring(duration: 1, bounce: 0.2).delay(0.2)) { shown = min(1, max(0, ratio)) }
            if ratio >= 1, !calme { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { beat = true } }
        }
        .onChange(of: ratio) { withAnimation(.spring(duration: 0.8)) { shown = min(1, max(0, ratio)) } }
        .accessibilityHidden(true)
    }
}

struct Vague: Shape {
    var level: Double, phase: Double
    var animatableData: Double { get { level } set { level = newValue } }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let y0 = r.maxY - r.height * CGFloat(level), h = 5.0
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        let w = Double(r.width)
        for x in stride(from: 0.0, through: w, by: 4) {
            let a: Double = x / max(w, 1) * 10 + phase
            p.addLine(to: CGPoint(x: r.minX + CGFloat(x), y: y0 + CGFloat(sin(a) * h)))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Réservoir rempli selon l'autonomie estimée.
struct Reservoir: View {
    let level: Double?
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        let color: Color = (level ?? 1) < 0.2 ? .orange : .lime
        ZStack {
            RoundedRectangle(cornerRadius: 22).fill(.white.opacity(0.06))
            TimelineView(.animation(minimumInterval: 1 / 30, paused: calme || level == nil)) { t in
                let p = calme ? 0 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
                ZStack {
                    Vague(level: shown, phase: p * 1.7 + 1.5).fill(color.opacity(0.35))
                    Vague(level: shown, phase: p * 2.4).fill(color.gradient.opacity(0.85))
                }
            }
            VStack {
                Text(level.map { "\(Int(($0 * 100).rounded())) %" } ?? "–").font(.system(size: 40, weight: .bold, design: .rounded))
                Text(level == nil ? "Niveau inconnu pour l'instant" : "niveau estimé").font(.footnote)
            }.shadow(color: .black.opacity(0.6), radius: 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.15)))
        .frame(height: 130)
        .onAppear { fill() }
        .onChange(of: level) { fill() }
        .accessibilityElement(children: .combine)
    }
    private func fill() { withAnimation(.spring(duration: 1.6, bounce: 0.25)) { shown = level ?? 0 } }
}

/// Ondes pendant la recherche Bluetooth.
struct Radar: View {
    var body: some View {
        TimelineView(.animation) { t in
            let p = t.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3) { i in
                    let f = (p / 2 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    Circle().stroke(Color.lime.opacity(1 - f), lineWidth: 2).scaleEffect(0.2 + 0.8 * f)
                }
                Image(systemName: "antenna.radiowaves.left.and.right").foregroundStyle(Color.lime)
            }
        }
        .frame(height: 110).frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}

/// Bilan affiché quand une sortie vient d'être enregistrée.
struct Bilan: View {
    let ride: Ride
    let close: () -> Void
    @State private var shown = false
    @State private var km = 0.0
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            if !calme {
                TimelineView(.animation) { t in
                    Canvas { g, size in
                        let time = t.date.timeIntervalSince(start)
                        for i in 0..<70 {
                            let a: Double = Double((i * 7919) % 997) / 997 * 2 * Double.pi
                            let d: Double = (120 + Double((i * 6101) % 991) / 991 * 330) * time
                            let x: Double = Double(size.width) / 2 + cos(a) * d
                            let y: Double = Double(size.height) * 0.42 + sin(a) * d + 260 * time * time
                            g.opacity = max(0, 1 - time / 1.8)
                            g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 7, height: 7)), with: .color(i % 4 == 0 ? .white : .lime))
                        }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            VStack(spacing: 18) {
                Image(systemName: "flag.checkered").font(.system(size: 50)).foregroundStyle(Color.lime).symbolEffect(.bounce, value: shown)
                Text("Sortie enregistrée").font(.title2.bold())
                Text(String(format: "%.1f km", km)).font(.system(size: 52, weight: .black, design: .rounded)).foregroundStyle(Color.lime)
                    .contentTransition(.numericText(value: km))
                HStack {
                    Figure(value: duration(ride.moving), label: "en roulant")
                    Figure(value: "\(Int(ride.average))", label: "km/h moyen")
                    Figure(value: "\(Int(ride.maxLean))°", label: "angle max estimé")
                }
                Button(action: close) { Text("Continuer").frame(maxWidth: .infinity) }.buttonStyle(BoutonVif())
            }
            .padding(26).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30)).padding(24)
            .scaleEffect(shown || calme ? 1 : 0.7).opacity(shown ? 1 : 0)
        }
        .sensoryFeedback(.success, trigger: shown)
        .onAppear {
            start = Date()
            withAnimation(.spring(duration: 0.5, bounce: 0.4)) { shown = true }
            withAnimation(.easeOut(duration: 1).delay(0.3)) { km = ride.km }
        }
    }
}
