import SwiftUI
import Nucleo

/// Quanto vuoi liberare. L'app trova la strada più corta e dice prima quanto ci vorrà.
struct SchermataObiettivo: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.dismiss) private var esci
    /// Il foglio è alto quanto quello che contiene: niente vuoto sotto l'ultima riga.
    @State private var alto: CGFloat = 330

    var body: some View {
        let p = libreria.piano, t = libreria.traguardi
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Titolo("Quanto liberi?", "Si comincia da quello che pesa di più. Niente si elimina finché non confermi.")
                ForEach(t, id: \.self) { riga(Formati.byte($0), p.stima($0), .byte($0)) }
                riga("Tutto", p.stima(.max), .tutto, circa: p.massimo)
            }.padding(.bottom, 12).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alto = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .pagina(indietro: "Chiudi", id: "obiettivo-chiudi", torna: { esci() })
        .presentationDetents([.height(Misure.testata + alto), .large])
    }

    private func riga(_ t: String, _ s: Piano.Stima, _ traguardo: Navigatore.Traguardo, circa: Int64? = nil) -> some View {
        let tempo = s.minuti <= 1 ? "un minuto o meno" : "circa \(Formati.numero(s.minuti)) minuti"
        let sotto = circa.map { "Fino a \(Formati.byte($0)), \(tempo)" } ?? "\(tempo.iniziale), \(s.scelte == 1 ? "basta una scelta" : "\(Formati.numero(s.scelte)) scelte")"
        return Button { guida.traguardo = traguardo; esci() } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 7) { Nome(t); Text(sotto).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading) }
                Spacer(minLength: 0)
                Freccia()
            }.padding(.horizontal, Misure.margine).padding(.vertical, 8).frame(minHeight: Misure.voce).contentShape(.rect)
        }
        .buttonStyle(Premuta()).accessibilityLabel("\(traguardo == .tutto ? "Rivedi tutto" : t), \(sotto)").accessibilityIdentifier(traguardo == .tutto ? "traguardo-tutto" : "traguardo")
    }
}
