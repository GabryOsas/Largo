import SwiftUI
import Nucleo

/// Quanto vuoi liberare: più è, più la parola è larga. L'app trova la strada più corta e dice prima quanto ci vorrà.
struct SchermataObiettivo: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.dismiss) private var esci
    @ScaledMetric(relativeTo: .subheadline) private var testo = 20.0

    var body: some View {
        let p = libreria.piano, t = libreria.traguardi
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(t.enumerated()), id: \.offset) { i, t2 in riga(Formati.byte(t2), p.stima(t2), .byte(t2), quota: 0.1 + 0.62 * Double(i) / Double(max(1, t.count))) }
                riga("Tutto", p.stima(.max), .tutto, circa: p.massimo, quota: 1)
                Text("Si comincia da quello che libera di più in meno tempo. Alla fine controlli e confermi.").didascalia().padding(.horizontal, Misure.margine).padding(.top, 10).padding(.bottom, 20)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .pagina("Quanto vuoi liberare?", indietro: "Chiudi", id: "obiettivo-chiudi", torna: { esci() })
        .presentationDetents([.height(Misure.testata + 110 + (74 + testo) * CGFloat(t.count + 1)), .large]).presentationCornerRadius(0)
    }

    private func riga(_ t: String, _ s: Piano.Stima, _ traguardo: Navigatore.Traguardo, circa: Int64? = nil, quota: Double) -> some View {
        let sotto = (circa.map { "Circa \(Formati.byte($0)), " } ?? "") + "\(Formati.quanti(s.scelte, "scelta", "scelte")), \(s.minuti == 1 ? "un minuto" : "\(Formati.numero(s.minuti)) minuti")"
        return Button { guida.traguardo = traguardo; esci() } label: {
            VStack(alignment: .leading, spacing: 8) { Scritta(testo: t, larga: Misure.parola(quota)); Text(sotto).font(.subheadline.weight(.medium)) }
                .padding(.horizontal, Misure.margine).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(Premuta()).accessibilityLabel("\(traguardo == .tutto ? "Rivedi tutto" : t), \(sotto)").accessibilityIdentifier(traguardo == .tutto ? "traguardo-tutto" : "traguardo")
    }
}
