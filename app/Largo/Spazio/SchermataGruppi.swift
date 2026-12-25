import SwiftUI
import Nucleo

/// Scatti simili, un gruppo per riga. Quelle con la spunta si eliminano, la migliore resta.
struct SchermataGruppi: View {
    private let categoria = Categoria.simili
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    /// Solo ciò che hai cambiato rispetto alla proposta: vero = da eliminare.
    @State private var cambi: [String: Bool] = [:]
    @State private var lavora = false
    @State private var guaio: String?
    @State private var esito: Esito?
    private struct Esito: Identifiable { let id = UUID(); var pulizia: Libreria.Pulizia, muro: [UIImage] }
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var mostra: Voluta?
    /// I gruppi tenuti per intero, con le scelte che avevano prima: escono subito dalla lista e si possono rimettere.
    @State private var tenuti: [[(id: String, prima: Scelta)]] = []

    private func via(_ id: String, _ g: Gruppo) -> Bool { cambi[id] ?? g.superflue(libreria.voce).contains(id) }

    private func scelte(_ gruppi: [Gruppo]) -> [String] {
        var viste = Set<String>()
        return gruppi.flatMap { g in g.voci.filter { via($0, g) } }.filter { viste.insert($0).inserted }
    }

    var body: some View {
        let gruppi = libreria.gruppiDaRivedere(categoria), s = scelte(gruppi), n = libreria.conta(s), p = libreria.peso(s)
        ScrollView {
            if gruppi.isEmpty { Libero("Tutto libero", "Non ci sono scatti da confrontare.") } else {
                LazyVStack(alignment: .leading, spacing: 28) {
                    Titolo(categoria.parola, "Quelle con la spunta si eliminano, la migliore resta. Tocca una foto per cambiare idea.").padding(.bottom, -16)
                    ForEach(gruppi) { g in riga(g).transition(.opacity) }
                }.padding(.bottom, 20)
            }
        }
        .scrollIndicators(.hidden)
        .fondo {
            if !tenuti.isEmpty { RigaAnnulla(testo: tenuti.count == 1 ? "Hai tenuto un gruppo intero" : "Hai tenuto \(Formati.numero(tenuti.count)) gruppi interi", azione: rimetti) }
            if !gruppi.isEmpty {
                Lastra(s.isEmpty ? "Restano tutte" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video))", sotto: s.isEmpty ? "tocca le foto da eliminare" : "liberi \(Formati.byte(p.byte))", ruolo: .destructive, lavora: lavora) { elimina(s, gruppi) }
                    .disabled(s.isEmpty).accessibilityIdentifier("gruppi-elimina")
            }
        }
        .pagina(categoria.titolo, dopo: true, indietro: "Spazio", torna: { esci() })
        .sheet(item: $mostra) { Informazioni(id: $0.id).presentationDetents([.medium, .large]) }
        .fullScreenCover(item: $esito) { e in Fatto(pulizia: e.pulizia, muro: e.muro) { esito = nil; if libreria.gruppiDaRivedere(categoria).isEmpty { esci() } } }
        .alert("Eliminazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
    }

    private func riga(_ g: Gruppo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(libreria.voce(g.voci[0])?.data?.giornoCompleto ?? "Senza data").font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(sotto(g)).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8).contentTransition(.numericText())
                }
                Spacer()
                Tasto("Tieni tutte", piccolo: true) { tieni(g) }.accessibilityIdentifier("gruppo-tieni")
            }.padding(.horizontal, Misure.margine)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Misure.varco) { ForEach(g.voci, id: \.self) { id in casella(id, g) } }
            }.scrollIndicators(.hidden).contentMargins(.horizontal, Misure.margine, for: .scrollContent)
        }
    }

    private func sotto(_ g: Gruppo) -> String {
        let t = g.voci.count, r = g.voci.filter { !via($0, g) }.count
        return "\(t) foto simili, " + (r == 0 ? "non ne resta nessuna" : r == t ? "restano tutte" : r == 1 ? "ne resta 1" : "ne restano \(r)")
    }

    private func tieni(_ g: Gruppo) {
        Vibra.tieni()
        withAnimation(.quieta) {
            tenuti.append(g.voci.map { ($0, libreria.scelta($0)) })
            for v in g.voci { cambi[v] = nil }
            libreria.correggi(g.voci, .tieni)
        }
    }

    private func rimetti() {
        guard let u = tenuti.last else { return }
        Vibra.tieni()
        withAnimation(.quieta) { for s in Set(u.map(\.prima)) { libreria.correggi(u.filter { $0.prima == s }.map(\.id), s) }; tenuti.removeLast() }
    }

    private func casella(_ id: String, _ g: Gruppo) -> some View {
        let v = libreria.voce(id), va = via(id, g)
        let r = CGFloat(max(1, v?.larghezza ?? 3)) / CGFloat(max(1, v?.altezza ?? 4))
        return Button {
            Vibra.tieni()
            withAnimation(fermo ? nil : .quieta) { cambi[id] = !va }
        } label: {
            let w = (176 * min(1.35, max(0.62, r))).rounded()
            VStack(alignment: .leading, spacing: 6) {
                Foto(id: id).frame(width: w, height: 176)
                    .overlay(alignment: .topLeading) { if v?.preferita == true { Targa("Preferita").padding(8) } }
                    .overlay(alignment: .bottomLeading) { if !va { Targa("Resta").padding(8) } }
                    .overlay(alignment: .bottomTrailing) { Segno(si: va).padding(8) }
                    .clipShape(.rect(cornerRadius: Misure.angolo))
                Text((id == g.migliore ? "La migliore, " : "") + Formati.byte(v?.peso ?? 0)).font(.footnote.weight(id == g.migliore ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.7).frame(width: w, alignment: .leading)
            }.contentShape(.rect)
        }
        .buttonStyle(Premuta())
        .contextMenu { Button("Informazioni") { mostra = Voluta(id: id) } } preview: { Anteprima(id: id).environment(libreria) }
        .accessibilityLabel(va ? "Da eliminare" : "Da tenere").accessibilityValue([v?.testoPeso, id == g.migliore ? "la migliore" : nil].compactMap { $0 }.joined(separator: ", "))
    }

    private func elimina(_ ids: [String], _ gruppi: [Gruppo]) {
        lavora = true
        Task {
            defer { lavora = false }
            do {
                let muro = await Fatto.muro(ids, libreria)
                guard let p = try await libreria.elimina(ids) else { return }
                // Su questi gruppi hai già scelto: quelle rimaste non si ripropongono.
                let via = Set(ids)
                for g in gruppi where g.voci.contains(where: { via.contains($0) || cambi[$0] != nil }) {
                    let resto = g.voci.filter { !via.contains($0) }
                    if resto.count > 1 { libreria.correggi(resto, .tieni) }
                }
                Vibra.riuscito(); cambi = [:]; tenuti = []; esito = Esito(pulizia: p, muro: muro)
            } catch { guaio = error.localizedDescription }
        }
    }
}
