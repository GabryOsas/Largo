import Photos
import SwiftUI
import Nucleo

/// Quello che aiuta a decidere: quando, quanto pesa e perché è finita fra le proposte.
struct Informazioni: View {
    var id: String
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var file: String?

    var body: some View {
        let v = libreria.voce(id), a = libreria.analisi(id)
        ScrollView {
            VStack(spacing: 0) {
                if let v {
                    if let d = v.data { riga("Data", "\(d.giornoCompleto), \(d.ora)") }
                    riga("Spazio", v.testoPeso)
                    riga("Dimensioni", "\(v.larghezza) × \(v.altezza)" + (v.video ? "" : ", \(megapixel(v))"))
                    if v.video { riga("Durata", Formati.durata(v.durata)) }
                    if let file { riga("Nome", file) }
                    if v.tratti.contains(.live), v.movimento > 0 { riga("Movimento Live", Formati.byte(v.movimento)) }
                    if let d = a?.difetto { riga("Perché è fra le venute male", d.rawValue) }
                }
            }.padding(.top, 8)
        }
        .pagina("Informazioni", indietro: "Chiudi", id: "informazioni-chiudi", torna: { esci() })
        .task { await leggi() }
    }

    private func riga(_ t: String, _ x: String) -> some View { LabeledContent { Text(x).fontWeight(.semibold).multilineTextAlignment(.trailing).textSelection(.enabled) } label: { Text(t) }.foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).padding(.vertical, 11) }
    private func megapixel(_ v: Voce) -> String { String(format: "%.0f MP", max(1, Double(v.pixel) / 1e6)) }

    private func leggi() async {
        guard let a = libreria.asset[id] else { return }
        file = await Archivista.risorse(a, .userInitiated).first { $0.type == .photo || $0.type == .video }?.originalFilename
    }
}
