import SwiftUI
import Nucleo

/// Copie e scatti simili, un gruppo per riga. Resta quello segnato con la spunta.
struct SchermataGruppi: View {
    var categoria: Categoria
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    /// Solo ciò che hai cambiato rispetto alla proposta: vero = da eliminare.
    @State private var cambi: [String: Bool] = [:]
    @State private var lavora = false
    @State private var guaio: String?
    @State private var esito: Libreria.Pulizia?
    @State private var mostra: Voluta?

    private var gruppi: [Gruppo] { categoria == .copie ? libreria.inventario.copie : libreria.inventario.simili }

    private func via(_ id: String, _ g: Gruppo) -> Bool { cambi[id] ?? g.superflue(libreria.voce).contains(id) }

    private var scelte: [String] {
        var viste = Set<String>()
        return gruppi.flatMap { g in g.voci.filter { via($0, g) } }.filter { viste.insert($0).inserted }
    }

    var body: some View {
        let s = scelte, n = libreria.conta(s), p = libreria.peso(s)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                ForEach(gruppi) { g in riga(g) }
            }.padding(.vertical, 14)
            if gruppi.isEmpty { ContentUnavailableView("Tutto a posto", systemImage: "checkmark", description: Text(categoria == .copie ? "Non ci sono copie identiche." : "Non ci sono scatti da confrontare.")).padding(.top, 120) }
        }
        .safeAreaBar(edge: .bottom) {
            if !gruppi.isEmpty {
                PulsanteGrande(s.isEmpty ? "Nessuna da eliminare" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video)), \(Peso.testo(p.byte, esatto: p.esatto))", ruolo: .destructive, lavora: lavora) { elimina(s) }
                    .disabled(s.isEmpty).padding(.horizontal, Misure.margine).padding(.vertical, 10).accessibilityIdentifier("gruppi-elimina")
            }
        }
        .navigationTitle(categoria.titolo).navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $mostra) { Informazioni(id: $0.id).presentationDetents([.medium, .large]) }
        .fullScreenCover(item: $esito) { e in Fatto(pulizia: e) { esito = nil; if gruppi.isEmpty { esci() } } }
        .alert("Eliminazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
    }

    private func riga(_ g: Gruppo) -> some View {
        let nessuna = g.voci.allSatisfy { !via($0, g) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(libreria.voce(g.voci[0])?.data?.giornoCompleto ?? "Senza data").font(.headline)
                    Text(sotto(g)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                // Se non si propone niente, non c'è niente da ripristinare.
                if !nessuna || !g.superflue(libreria.voce).isEmpty {
                    Button(nessuna ? "Ripristina" : "Tieni tutte") {
                        withAnimation(.quieta) { for v in g.voci { cambi[v] = nessuna ? nil : false } }
                    }.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                }
            }.padding(.horizontal, Misure.margine)
            ScrollView(.horizontal) {
                LazyHStack(spacing: Misure.fessura) {
                    ForEach(g.voci, id: \.self) { id in casella(id, g) }
                }
            }.scrollIndicators(.hidden).frame(height: 190)
        }
    }

    private func sotto(_ g: Gruppo) -> String {
        if categoria == .copie { return "\(g.voci.count) copie identiche" }
        return "\(g.voci.count) scatti" + (g.motivi.first.map { ". Migliore: \($0.rawValue.minuscola)" } ?? "")
    }

    private func casella(_ id: String, _ g: Gruppo) -> some View {
        let v = libreria.voce(id), va = via(id, g)
        let r = CGFloat(max(1, v?.larghezza ?? 3)) / CGFloat(max(1, v?.altezza ?? 4))
        return Button {
            Vibra.tieni()
            // Non si può eliminare un gruppo intero da qui: ne resta sempre almeno uno.
            if !va, g.voci.filter({ !via($0, g) }).count == 1 { return }
            withAnimation(.quieta) { cambi[id] = !va }
        } label: {
            Foto(id: id).frame(width: 190 * min(1.5, max(0.6, r)), height: 190).opacity(va ? 0.45 : 1)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: va ? "trash.fill" : "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 30, height: 30).background(va ? Color.red : .green, in: .circle).padding(8)
                }
                .overlay(alignment: .bottomLeading) { Text(v?.testoPeso ?? "").font(.caption.weight(.semibold)).sopraFoto().padding(10) }
                .overlay(alignment: .topLeading) { if v?.preferita == true { Image(systemName: "heart.fill").font(.footnote).sopraFoto().padding(10) } }
                .contentShape(.rect)
        }
        .buttonStyle(Premuta())
        .contextMenu { Button("Informazioni", systemImage: "info.circle") { mostra = Voluta(id: id) } } preview: { Anteprima(id: id).environment(libreria) }
        .accessibilityLabel(va ? "Da eliminare" : "Da tenere").accessibilityValue([v?.testoPeso, id == g.migliore ? "Consigliata" : nil].compactMap { $0 }.joined(separator: ", "))
    }

    private func elimina(_ ids: [String]) {
        lavora = true
        Task {
            defer { lavora = false }
            do { if let p = try await libreria.elimina(ids) { Vibra.riuscito(); cambi = [:]; esito = p } } catch { guaio = error.localizedDescription }
        }
    }
}
