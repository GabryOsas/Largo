import SwiftUI
import Nucleo

/// Quello che si può fare a un video perché occupi meno.
enum Attrezzo: Hashable { case comprimi, taglia }

/// Prima di comprimere o tagliare: quale video. Ci sono tutti, dal più pesante, ognuno con quanto pesa e quanto dura.
struct SchermataVideo: View {
    var attrezzo: Attrezzo
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    /// Si mettono in ordine una volta sola, a pesi noti: mentre guardi stanno fermi.
    @State private var ordine: [String]?
    @State private var scelti = Set<String>()
    @State private var lavoro: Lavoro?

    private struct Lavoro: Identifiable { let id = UUID(); var video: [String] }

    var body: some View {
        let voci = (ordine ?? []).filter { libreria.voce($0) != nil }, s = voci.filter(scelti.contains)
        ScrollView {
            if ordine == nil { Titolo("Quale video?", "Misuro quanto pesano") }
            else if voci.isEmpty { Libero("Nessun video", "Qui compaiono i video che Largo può vedere.") }
            else {
                Titolo("Quale video?", attrezzo == .taglia ? "Tocca quello da accorciare. Prima i più pesanti." : "Tocca quelli da comprimere. Prima i più pesanti.")
                LazyVGrid(columns: Misure.griglia(2), spacing: Misure.filo) {
                    ForEach(voci, id: \.self) { id in
                        Casella(id: id, segnata: scelti.contains(id), colonne: 2, rosso: false, etichetta: etichetta(id)) {
                            Vibra.tieni()
                            if attrezzo == .taglia { lavoro = Lavoro(video: [id]) } else if scelti.remove(id) == nil { scelti.insert(id) }
                        }
                    }
                }.padding(.horizontal, Misure.margine).padding(.bottom, 20)
            }
        }
        .scrollIndicators(.hidden)
        .fondo {
            // Se ne taglia uno per volta, e basta toccarlo. Da comprimere se ne possono scegliere tanti.
            if attrezzo == .comprimi, !voci.isEmpty {
                Lastre(Lastra("Continua", sotto: s.isEmpty ? "prima tocca un video qui sopra" : "\(Formati.elementi(foto: 0, video: s.count)), \(Formati.byte(libreria.peso(s).byte))", id: "video-continua", spenta: s.isEmpty) { lavoro = Lavoro(video: s) })
            }
        }
        .pagina(attrezzo == .taglia ? "Taglia" : "Comprimi", dopo: true, indietro: "Spazio", torna: { esci() })
        .task(id: libreria.edizione) {
            await libreria.pesaSubito(video)
            if !Task.isCancelled { ordine = video.sorted { peso($0) > peso($1) } }
        }
        .fullScreenCover(item: $lavoro) { l in
            switch attrezzo { case .comprimi: SchermataComprimi(ids: l.video); case .taglia: SchermataTaglia(id: l.video[0]) }
        }
    }

    /// Quelli già segnati da eliminare restano fuori: alleggerirli non serve.
    private var video: [String] { libreria.voci.filter { $0.video && libreria.scelta($0.id) != .elimina }.map(\.id) }
    private func peso(_ id: String) -> Int64 { libreria.voce(id)?.peso ?? 0 }
    private func etichetta(_ id: String) -> String { "\(Formati.byte(peso(id))), \(Formati.durata(libreria.voce(id)?.durata ?? 0))" }
}
