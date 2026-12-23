import PhotosUI
import SwiftUI
import Nucleo

struct SchermataStrumenti: View {
    enum Attrezzo: String, Identifiable { case comprimi, taglia, migliora, colora, sfondo; var id: String { rawValue } }
    private struct Lavoro: Identifiable { let id = UUID(); var attrezzo: Attrezzo; var foto: [String] }
    @Environment(Libreria.self) private var libreria
    @State private var attrezzo: Attrezzo?
    @State private var scegli = false
    @State private var presi: [PhotosPickerItem] = []
    @State private var lavoro: Lavoro?
    @State private var fuori = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Misure.fessura) {
                    let pesanti = libreria.inventario[.video]
                    fascia(.comprimi, "Comprimi video", pesanti.vuota ? "Stesso video, meno spazio" : "\(Formati.quanti(pesanti.voci.count, "video pesante", "video pesanti")), \(Formati.byte(pesanti.byte))", 176) { Foto(id: pesanti.voci.first ?? video.first) }
                    fascia(.taglia, "Taglia e dividi", "Senza perdere qualità", 132) { Foto(id: video.dropFirst().first ?? video.first) }
                    if Modelli.presente(.dettaglio) {
                        fascia(.migliora, "Migliora", "Più dettaglio alle foto piccole o sfocate", 132) {
                            // Metà com'era e metà com'è: il testo non serve.
                            Foto(id: figure.first).overlay { Foto(id: figure.first, scala: 0.05).mask(alignment: .leading) { GeometryReader { g in Rectangle().frame(width: g.size.width / 2) } } }
                        }
                    }
                    if Modelli.presente(.colore) {
                        fascia(.colora, "Colora", "Ridà colore al bianco e nero", 132) {
                            Foto(id: colorata).overlay { Foto(id: colorata).saturation(0).mask(alignment: .leading) { GeometryReader { g in Rectangle().frame(width: g.size.width / 2) } } }
                        }
                    }
                    fascia(.sfondo, "Togli lo sfondo", "Ritaglia persone, animali e oggetti", 132) { Foto(id: figure.dropFirst().first ?? figure.first) }
                }.padding(.vertical, 8)
            }
            .navigationTitle("Strumenti").toolbarTitleDisplayMode(.inlineLarge)
        }
        .photosPicker(isPresented: $scegli, selection: $presi, maxSelectionCount: attrezzo == .comprimi ? nil : 1, matching: attrezzo == .comprimi || attrezzo == .taglia ? .videos : .images, photoLibrary: .shared())
        .onChange(of: presi) { _, p in
            guard let attrezzo, !p.isEmpty else { return }
            let ids = p.compactMap(\.itemIdentifier).filter { libreria.asset[$0] != nil }
            presi = []
            guard !ids.isEmpty else { fuori = true; return }
            // Il selettore deve prima chiudersi, altrimenti la schermata successiva non si apre.
            Task { try? await Task.sleep(for: .milliseconds(450)); lavoro = Lavoro(attrezzo: attrezzo, foto: ids) }
        }
        .alert("Largo non può aprirla", isPresented: $fuori) { Button("OK") {} } message: { Text("Non è nella tua libreria: forse sta in un album condiviso, oppure Largo vede solo alcune foto.") }
        .fullScreenCover(item: $lavoro) { l in
            Group { switch l.attrezzo {
            case .comprimi: SchermataComprimi(ids: l.foto)
            case .taglia: SchermataTaglia(id: l.foto[0])
            case .migliora: SchermataRitocco(tipo: .migliora, id: l.foto[0])
            case .colora: SchermataRitocco(tipo: .colora, id: l.foto[0])
            case .sfondo: SchermataSfondo(id: l.foto[0])
            } }
            // Senza un fondo proprio, sotto si vedeva la schermata Strumenti.
            .background(Color(.systemBackground).ignoresSafeArea()).presentationBackground(Color(.systemBackground))
        }
    }

    private var video: [String] { libreria.voci.lazy.filter(\.video).prefix(8).map(\.id) }
    private var belle: [String] { libreria.fasce.prefix(12).compactMap(\.copertina) }
    /// Prima chi ha un volto, poi le copertine, senza ripetere la stessa foto in due fasce.
    private var figure: [String] { ritratti + belle.filter { !ritratti.contains($0) } }
    private var colorata: String? { let usate = figure.prefix(2); let libere = belle.filter { !usate.contains($0) }; return libere.dropFirst(2).first ?? libere.first ?? belle.first }
    private var ritratti: [String] {
        let v = libreria.voci.lazy.filter { !$0.video && $0.tratti.isDisjoint(with: [.screenshot, .ricevuta]) && (libreria.analisi($0.id)?.qualitaVolti ?? 0) > 0.4 }.prefix(2).map(\.id)
        return Array(v)
    }

    private func fascia(_ a: Attrezzo, _ t: String, _ s: String, _ h: CGFloat, @ViewBuilder _ foto: () -> some View) -> some View {
        Button { attrezzo = a; scegli = true } label: {
            foto().frame(height: h).overlay { Velo(forza: 0.68) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 1) { Text(t).font(.largo(.title2, .heavy)); Text(s).font(.subheadline) }.sopraFoto().lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, Misure.margine).padding(.bottom, 14)
                }.contentShape(.rect).accessibilityElement(children: .combine)
        }.buttonStyle(Premuta()).accessibilityIdentifier("strumento-\(a.rawValue)")
    }
}
