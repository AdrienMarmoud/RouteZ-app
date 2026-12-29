import SwiftUI

/// Image de la moto, sur fond transparent.
/// « ma-moto-… » montre la vraie moto : ce fichier privé, absent de ce dépôt, est ajouté à l’IPA après la compilation. Sans lui, la moto dessinée sert partout.
struct MotoImage: View {
    let vue: String

    var body: some View {
        if let image = UIImage(named: "ma-moto-\(vue).png") ?? UIImage(named: "moto-\(vue).png") {
            Image(uiImage: image).resizable().scaledToFit()
        }
    }
}

/// Moto vue de derrière, qui penche avec l'angle estimé.
struct MotoPenchee: View {
    let lean: Double
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        // L'image est centrée sur le pneu arrière, qui touche le bas : la moto pivote sur son point de contact.
        MotoImage(vue: "dos")
            .rotationEffect(.degrees(lean), anchor: .bottom)
            .animation(calme ? nil : .smooth(duration: 0.5), value: lean)
            .accessibilityHidden(true)
    }
}
