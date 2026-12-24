import SwiftUI
import Nucleo

/// I doppioni, una foto per riga. Le copie sono identiche: mostrarle una accanto all'altra non aiuta a scegliere, conta quante sono e quanto liberano.
struct SchermataCopie: View {
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @Environment(\.accessibilityReduceMotion) private var fermo
    /// I gruppi trovati aprendo la pagina: restano in elenco anche quando decidi di tenerli tutti, così si cambia idea.
    @State private var lista: [Gruppo] = []
    /// Quelli a cui hai tolto la spunta, con le scelte che avevano prima.
    @State private var tenuti: [String: [(id: String, prima: Scelta)]] = [:]
    @State private var lavora = false
    @State private var guaio: String?
    @State private var esito: Esito?
    private struct Esito: Identifiable { let id = UUID(); var pulizia: Libreria.Pulizia, muro: [UIImage] }

    /// Le copie in più di un gruppo. Le preferite restano comunque.
    private func inPiu(_ g: Gruppo) -> [String] { Array(g.superflue(libreria.voce)).filter { libreria.asset[$0] != nil } }
    private var scelti: [Gruppo] { lista.filter { tenuti[$0.id] == nil } }

    var body: some View {
        let s = scelti, ids = s.flatMap(inPiu), p = libreria.peso(ids)
        ScrollView {
            if lista.isEmpty { Libero("Tutto libero", "Non ci sono copie identiche.") } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        Nome(Categoria.copie.parola, alta: Misure.titolo)
                        Text("Di ogni foto resta una copia, la migliore.").font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    }.padding(.horizontal, Misure.margine).padding(.top, 12).padding(.bottom, 16)
                    ForEach(lista) { riga($0) }
                }.padding(.bottom, 12)
            }
        }
        .scrollIndicators(.hidden)
        .fondo {
            if !lista.isEmpty {
                Lastra(ids.isEmpty ? "Restano tutte" : "Elimina \(Formati.quanti(ids.count, "copia", "copie")), \(Formati.byte(p.byte))", ruolo: ids.isEmpty ? nil : .destructive, lavora: lavora) { elimina(ids, s) }.disabled(ids.isEmpty).accessibilityIdentifier("gruppi-elimina")
            }
        }
        .pagina(Categoria.copie.titolo, dopo: true, indietro: "Spazio", torna: { esci() }) {
            if !lista.isEmpty { Comando(s.isEmpty ? "Seleziona tutto" : "Deseleziona tutto") { cambia(s.isEmpty ? lista : s) }.accessibilityIdentifier("tutte") }
        }
        .onAppear(perform: aggiorna).onChange(of: libreria.edizione) { aggiorna() }
        .fullScreenCover(item: $esito) { e in Fatto(pulizia: e.pulizia, muro: e.muro) { esito = nil; if lista.isEmpty { esci() } } }
        .alert("Eliminazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
    }

    private func riga(_ g: Gruppo) -> some View {
        let via = inPiu(g), si = tenuti[g.id] == nil
        return Button { cambia([g]) } label: {
            HStack(spacing: 14) {
                Foto(id: g.migliore).frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(g.voci.count) copie identiche").font(.body.weight(.semibold))
                    Text(libreria.voce(g.migliore)?.data?.giornoCompleto ?? "Senza data").font(.subheadline)
                    Text(si ? "\(Formati.quanti(via.count, "copia da eliminare", "copie da eliminare")), \(Formati.byte(libreria.peso(via).byte))" : "Restano tutte").font(.footnote.weight(.medium)).contentTransition(.opacity)
                }
                Spacer(minLength: 0)
                Segno(si: si, suFoto: false)
            }
            .foregroundStyle(Color.inchiostro).padding(.vertical, 10).overlay(alignment: .top) { Filo() }.padding(.horizontal, Misure.margine).contentShape(.rect)
        }
        .buttonStyle(Premuta())
        .contextMenu {} preview: { Anteprima(id: g.migliore).environment(libreria) }
        .accessibilityLabel("\(g.voci.count) copie identiche, \(libreria.voce(g.migliore)?.data?.giornoCompleto ?? "senza data")").accessibilityValue(si ? "Ne resta una" : "Restano tutte").accessibilityIdentifier("gruppo-copie")
    }

    /// Solo gruppi da cui c'è qualcosa da togliere. Quelli nuovi si aggiungono in fondo: l'elenco non salta sotto il dito.
    private func aggiorna() {
        let ora = libreria.gruppiDaRivedere(.copie).filter { !inPiu($0).isEmpty }
        lista = lista.filter { g in tenuti[g.id] != nil || ora.contains { $0.id == g.id } } + ora.filter { n in !lista.contains { $0.id == n.id } }
    }

    private func cambia(_ g: [Gruppo]) {
        Vibra.tieni()
        withAnimation(fermo ? nil : .quieta) {
            for x in g {
                if let u = tenuti.removeValue(forKey: x.id) { for s in Set(u.map(\.prima)) { libreria.correggi(u.filter { $0.prima == s }.map(\.id), s) } }
                else { tenuti[x.id] = x.voci.map { ($0, libreria.scelta($0)) }; libreria.correggi(x.voci, .tieni) }
            }
        }
    }

    private func elimina(_ ids: [String], _ gruppi: [Gruppo]) {
        lavora = true
        Task {
            defer { lavora = false }
            do {
                let muro = await Fatto.muro(ids, libreria), via = Set(ids)
                guard let p = try await libreria.elimina(ids) else { return }
                // Su questi gruppi hai già scelto: quelle rimaste non si ripropongono.
                for g in gruppi { let resto = g.voci.filter { !via.contains($0) }; if resto.count > 1 { libreria.correggi(resto, .tieni) } }
                let fatti = Set(gruppi.map(\.id)); lista.removeAll { fatti.contains($0.id) }
                Vibra.riuscito(); esito = Esito(pulizia: p, muro: muro)
            } catch { guaio = error.localizedDescription }
        }
    }
}
