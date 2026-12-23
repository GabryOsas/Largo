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
            LazyVStack(alignment: .leading, spacing: 28) {
                ForEach(gruppi) { g in riga(g) }
            }.padding(.vertical, 12)
            if gruppi.isEmpty { ContentUnavailableView("Tutto a posto", systemImage: "checkmark", description: Text(categoria == .copie ? "Non ci sono copie identiche." : "Non ci sono scatti da confrontare.")).padding(.top, 120) }
        }
        .safeAreaBar(edge: .bottom) {
            if !gruppi.isEmpty {
                PulsanteGrande(s.isEmpty ? "Nessuna da eliminare" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video)), \(Formati.byte(p.byte))", ruolo: .destructive, lavora: lavora) { elimina(s) }
                    .disabled(s.isEmpty).padding(.horizontal, Misure.margine).padding(.vertical, 8).accessibilityIdentifier("gruppi-elimina")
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
                    }.font(.subheadline)
                }
            }.padding(.horizontal, Misure.margine)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 8) {
                    ForEach(g.voci, id: \.self) { id in casella(id, g) }
                }
            }.scrollIndicators(.hidden).contentMargins(.horizontal, Misure.margine, for: .scrollContent)
        }
    }

    private func sotto(_ g: Gruppo) -> String {
        if categoria == .copie { return "\(g.voci.count) copie identiche" }
        return "\(g.voci.count) scatti"
    }

    private func casella(_ id: String, _ g: Gruppo) -> some View {
        let v = libreria.voce(id), va = via(id, g)
        let r = CGFloat(max(1, v?.larghezza ?? 3)) / CGFloat(max(1, v?.altezza ?? 4))
        return Button {
            // Delle copie ne resta sempre almeno una; fra gli scatti simili si può decidere che non ne serve nessuno.
            if categoria == .copie, !va, g.voci.filter({ !via($0, g) }).count == 1 { Vibra.no(); return }
            Vibra.tieni()
            withAnimation(.quieta) { cambi[id] = !va }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Foto(id: id).frame(width: 168 * min(1.4, max(0.62, r)), height: 168)
                    .overlay { if va { Color.black.opacity(0.35) } }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: va ? "trash.fill" : "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 28, height: 28).background(va ? Color.red : .green, in: .circle).padding(8)
                    }
                    .overlay(alignment: .topLeading) { if v?.preferita == true { Image(systemName: "heart.fill").font(.footnote).sopraFoto().padding(10) } }
                    .clipShape(.rect(cornerRadius: Misure.angoloMedio, style: .continuous))
                Text(id == g.migliore && categoria == .simili ? "Consigliata" : Formati.byte(v?.peso ?? 0)).font(.footnote.weight(id == g.migliore && categoria == .simili ? .semibold : .regular)).foregroundStyle(id == g.migliore && categoria == .simili ? .primary : .secondary)
            }.contentShape(.rect)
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
