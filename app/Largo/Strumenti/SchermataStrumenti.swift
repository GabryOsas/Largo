import PhotosUI
import SwiftUI
import Nucleo

struct SchermataStrumenti: View {
    enum Attrezzo: String, Identifiable { case comprimi, taglia; var id: String { rawValue } }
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
                    fascia(.comprimi, "Comprimi video", pesanti.vuota ? "Stesso video, meno spazio" : "\(Formati.quanti(pesanti.voci.count, "video pesante", "video pesanti")), \(Formati.byte(pesanti.byte))") { Foto(id: pesanti.voci.first ?? video.first) }
                    fascia(.taglia, "Taglia e dividi", "Tieni solo il pezzo che ti serve, senza perdere qualità") { Foto(id: video.dropFirst().first ?? video.first) }
                }.padding(.vertical, 8)
            }
            .navigationTitle("Strumenti").toolbarTitleDisplayMode(.inlineLarge)
        }
        .photosPicker(isPresented: $scegli, selection: $presi, maxSelectionCount: attrezzo == .comprimi ? nil : 1, matching: .videos, photoLibrary: .shared())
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
            } }
            // Senza un fondo proprio, sotto si vedeva la schermata Strumenti.
            .background(Color(.systemBackground).ignoresSafeArea()).presentationBackground(Color(.systemBackground))
        }
    }

    private var video: [String] { libreria.voci.lazy.filter(\.video).prefix(8).map(\.id) }

    private func fascia(_ a: Attrezzo, _ t: String, _ s: String, @ViewBuilder _ foto: () -> some View) -> some View {
        Button { attrezzo = a; scegli = true } label: {
            // Due sole voci: si dividono lo schermo invece di lasciarlo mezzo vuoto.
            foto().containerRelativeFrame(.vertical) { h, _ in max(180, (h - 16 - Misure.fessura) / 2) }.clipped().overlay { Velo(forza: 0.68) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 1) { Text(t).font(.largo(.title2, .heavy)); Text(s).font(.subheadline) }.sopraFoto().lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, Misure.margine).padding(.bottom, 14)
                }.contentShape(.rect).accessibilityElement(children: .combine)
        }.buttonStyle(Premuta()).accessibilityIdentifier("strumento-\(a.rawValue)")
    }
}
