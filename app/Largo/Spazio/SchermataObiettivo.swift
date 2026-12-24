import SwiftUI
import Nucleo

/// Quanto vuoi liberare. L'app trova la strada più corta e dice prima quanto ci vorrà.
struct SchermataObiettivo: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.dismiss) private var esci
    @ScaledMetric(relativeTo: .subheadline) private var testo = 20.0

    var body: some View {
        let p = libreria.piano, t = libreria.traguardi
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(t, id: \.self) { riga(Formati.byte($0), p.stima($0), .byte($0)) }
                riga("Tutto", p.stima(.max), .tutto, circa: p.massimo)
                Text("Si comincia da quello che libera di più in meno tempo. Alla fine controlli e confermi.").didascalia().padding(.horizontal, Misure.margine).padding(.top, 10).padding(.bottom, 20)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .pagina("Quanto vuoi liberare?", indietro: "Chiudi", id: "obiettivo-chiudi", torna: { esci() })
        .presentationDetents([.height(Misure.testata + 100 + (65 + testo) * CGFloat(t.count + 1)), .large]).presentationCornerRadius(0)
    }

    private func riga(_ t: String, _ s: Piano.Stima, _ traguardo: Navigatore.Traguardo, circa: Int64? = nil) -> some View {
        let sotto = (circa.map { "Circa \(Formati.byte($0)), " } ?? "") + "\(Formati.quanti(s.scelte, "scelta", "scelte")), \(s.minuti == 1 ? "un minuto" : "\(Formati.numero(s.minuti)) minuti")"
        return Button { guida.traguardo = traguardo; esci() } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 9) { Nome(t, alta: 26); Text(sotto).font(.subheadline.weight(.medium)) }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.55)
            }.padding(.vertical, 15).overlay(alignment: .top) { Filo() }.padding(.horizontal, Misure.margine).contentShape(.rect)
        }
        .buttonStyle(Premuta()).accessibilityLabel("\(traguardo == .tutto ? "Rivedi tutto" : t), \(sotto)").accessibilityIdentifier(traguardo == .tutto ? "traguardo-tutto" : "traguardo")
    }
}
