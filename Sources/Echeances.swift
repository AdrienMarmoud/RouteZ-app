import SwiftUI

/// Les échéances lues sur la moto, dans l'onglet Entretien.
struct EcheancesMoto: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Section {
            if store.bikeDues.isEmpty {
                Text(store.book.reminderReading == nil ? "Pas encore lues. Touche « Lire en direct » dans l'onglet Moto." : "Aucune échéance réglée dans la moto.")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.bikeDues, id: \.name) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name)
                    Barre(ratio: item.due.ratio)
                    Text(item.due.text).font(.subheadline).foregroundStyle(item.due.ratio >= 1 ? Color.red : Color.secondary)
                }
            }
        } header: { Text("Prévues par la moto") } footer: {
            if let r = store.book.reminderReading {
                Text("Lu le \(r.date.formatted(date: .abbreviated, time: .omitted)). Ces échéances sont réglées dans le tableau de bord. Une date dépassée peut venir d'un rappel non remis à zéro après l'entretien : vérifie ta facture. La moto n'indique pas les entretiens déjà faits.")
            }
        }
    }
}
