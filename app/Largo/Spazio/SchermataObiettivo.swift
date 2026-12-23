import SwiftUI
import Nucleo

/// Quanto vuoi liberare: l'app trova la strada più corta e dice prima quanto ci vorrà.
struct SchermataObiettivo: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.dismiss) private var esci
    @ScaledMetric private var altezza = 74.0

    var body: some View {
        let p = libreria.piano, t = libreria.traguardi
        NavigationStack {
            List {
                Section {
                    ForEach(t, id: \.self) { t in riga(Formati.byte(t), p.stima(t), .byte(t)) }
                    riga("Rivedi tutto", p.stima(.max), .tutto, circa: p.massimo)
                } footer: { Text("Si comincia da quello che libera di più in meno tempo. Alla fine controlli e confermi.") }.listSectionMargins(.top, 12)
            }
            .navigationTitle("Quanto vuoi liberare?").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.tint(.primary).accessibilityIdentifier("obiettivo-chiudi") } }
        }
        .presentationDetents([.height(166 + altezza * CGFloat(t.count + 1)), .large]).presentationBackground(Color(.systemGroupedBackground))
    }

    private func riga(_ t: String, _ s: Piano.Stima, _ traguardo: Navigatore.Traguardo, circa: Int64? = nil) -> some View {
        Button { guida.traguardo = traguardo; esci() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t).font(.title3.weight(.semibold))
                    Text((circa.map { "Circa \(Formati.byte($0)), " } ?? "") + "\(Formati.quanti(s.scelte, "scelta", "scelte")), \(s.minuti == 1 ? "un minuto" : "\(Formati.numero(s.minuti)) minuti")").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }.padding(.vertical, 4).contentShape(.rect)
        }.buttonStyle(.plain).accessibilityIdentifier(traguardo == .tutto ? "traguardo-tutto" : "traguardo")
    }
}
