import SwiftUI

/// Le « Z » de l'icône. Mêmes points que `icone` dans Outils/textures/dessin.html.
struct LogoZ: Shape {
    static let ratio = 624.0 / 500.0
    func path(in r: CGRect) -> Path {
        let pts: [(Double, Double)] = [(256, 262), (818, 262), (818, 384), (484, 640), (824, 640), (768, 762), (206, 762), (206, 640), (540, 384), (200, 384)]
        var p = Path()
        p.addLines(pts.map { (px, py) -> CGPoint in
            let fx = CGFloat((px - 200) / 624), fy = CGFloat((py - 262) / 500)
            return CGPoint(x: r.minX + fx * r.width, y: r.minY + fy * r.height)
        })
        p.closeSubpath()
        return p
    }
}

struct LogoLigne: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 479.0 / 624 * r.width, y: r.minY + 122.0 / 500 * r.height))
        p.addLine(to: CGPoint(x: r.minX + 145.0 / 624 * r.width, y: r.minY + 378.0 / 500 * r.height))
        return p
    }
}

/// Logo dont la ligne de route défile.
struct LogoAnime: View {
    var width = 120.0
    var trace = 1.0
    var fill = 1.0
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        let k = width / 624
        ZStack {
            LogoZ().fill(LinearGradient(colors: [Color(red: 0.84, green: 1, blue: 0.23), .lime, Color(red: 0.44, green: 0.66, blue: 0)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                .opacity(fill)
                .shadow(color: .lime.opacity(0.5 * fill), radius: width / 9)
            LogoZ().trim(from: 0, to: trace).stroke(Color.lime, style: StrokeStyle(lineWidth: max(1.5, width / 60), lineJoin: .round))
            TimelineView(.animation(minimumInterval: 1 / 60, paused: calme || fill == 0)) { t in
                let phase = calme ? 0 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 116 * 2
                LogoLigne().stroke(Color(red: 0.06, green: 0.07, blue: 0.08), style: StrokeStyle(lineWidth: 26 * k, dash: [74 * k, 42 * k], dashPhase: -phase * k))
            }
            .opacity(fill)
        }
        .frame(width: width, height: width / LogoZ.ratio)
        .accessibilityHidden(true)
    }
}

/// Ouverture : le Z se trace, se remplit, puis on passe à travers.
struct Intro: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calme
    @State private var trace = 0.0
    @State private var fill = 0.0
    @State private var lines = false
    @State private var letters = 0
    @State private var leaving = false
    private let name = Array("RouteZ")

    var body: some View {
        ZStack {
            Color("Fond").ignoresSafeArea()
            RadialGradient(colors: [Color.lime.opacity(0.20 * fill), .clear], center: .center, startRadius: 10, endRadius: 320).ignoresSafeArea()
            if !calme { SpeedLines(active: lines).ignoresSafeArea() }
            VStack(spacing: 34) {
                LogoAnime(width: 190, trace: trace, fill: fill)
                    .scaleEffect(leaving && !calme ? 9 : 1)
                HStack(spacing: 1) {
                    ForEach(name.indices, id: \.self) { i in
                        Text(String(name[i]))
                            .foregroundStyle(i == name.count - 1 ? Color.lime : .white)
                            .opacity(i < letters ? 1 : 0)
                            .offset(x: i < letters || calme ? 0 : 46)
                            .blur(radius: i < letters || calme ? 0 : 8)
                    }
                }
                .font(.system(size: 40, weight: .black, design: .rounded).italic())
                .opacity(leaving ? 0 : 1)
                .accessibilityElement(children: .ignore).accessibilityLabel("RouteZ")
            }
        }
        .opacity(leaving ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        .task {
            if calme {
                trace = 1; fill = 1; letters = name.count
                try? await Task.sleep(for: .seconds(0.7))
                leave(); return
            }
            withAnimation(.easeInOut(duration: 0.75)) { trace = 1 }
            try? await Task.sleep(for: .seconds(0.55))
            lines = true
            withAnimation(.easeOut(duration: 0.35)) { fill = 1 }
            for i in 1...name.count {
                withAnimation(.spring(duration: 0.4, bounce: 0.3)) { letters = i }
                try? await Task.sleep(for: .seconds(0.06))
            }
            try? await Task.sleep(for: .seconds(0.65))
            leave()
        }
    }

    private func leave() {
        guard !leaving else { return }
        withAnimation(.easeIn(duration: 0.4)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: done)
    }
}

struct SpeedLines: View {
    var active: Bool
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation(paused: !active)) { t in
            Canvas { g, size in
                guard active else { return }
                let time = t.date.timeIntervalSince(start)
                for i in 0..<26 {
                    let a = Double((i * 7919) % 997) / 997, b = Double((i * 6101) % 991) / 991
                    let speed = 700 + 900 * a, len = 60 + 160 * b
                    let w = Double(size.width), span: Double = w + len * 2
                    let run: Double = time * speed + b * span
                    let x: Double = w + len - run.truncatingRemainder(dividingBy: span)
                    let y: Double = a * Double(size.height)
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + len, y: y))
                    g.stroke(p, with: .color(.lime.opacity(0.08 + 0.22 * b)), style: StrokeStyle(lineWidth: 1 + 2 * b, lineCap: .round))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
