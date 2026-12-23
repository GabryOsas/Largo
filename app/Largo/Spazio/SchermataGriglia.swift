import SwiftUI
import Nucleo

/// Una categoria in griglia: scegli tu che cosa eliminare, oppure scorri una foto alla volta.
struct SchermataGriglia: View {
    var categoria: Categoria
    @Environment(Libreria.self) private var libreria

    private var modo: GrigliaScelta<Spiegazione>.Modo { categoria == .live ? .live : categoria == .video || categoria == .registrazioni ? .video : .foto }

    var body: some View {
        let voci = libreria.daRivedere(categoria)
        GrigliaScelta(sezioni: modo == .foto ? libreria.perMese(voci) : [Sezione(titolo: nil, voci: voci)], modo: modo, mazzo: .categoria(categoria), etichetta: etichetta) { Spiegazione(testo: spiegazione) }
            .navigationTitle(categoria.titolo).navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
    }

    private var spiegazione: String? {
        switch categoria {
        case .difettose: "Sfocate, troppo buie, troppo chiare o senza soggetto."
        case .ricevute: "Arrivate da chat, siti e altre app."
        case .servizio: "Scontrini, documenti e lavagne."
        case .live: "La foto resta. Se ne va solo il breve video."
        case .proposte: "Somigliano a quelle che hai già eliminato."
        default: nil
        }
    }

    private func etichetta(_ id: String) -> String? {
        guard let v = libreria.voce(id) else { return nil }
        return switch categoria {
        case .video, .registrazioni: "\(Formati.byte(v.peso)), \(Formati.durata(v.durata))"
        case .live: Formati.byte(v.movimento)
        case .difettose: libreria.analisi(id)?.difetto?.rawValue
        default: nil
        }
    }
}

struct Spiegazione: View {
    var testo: String?
    var body: some View {
        if let testo { Text(testo).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 4).padding(.bottom, 12) }
    }
}

struct Sezione: Identifiable {
    var titolo: String?
    var sotto: String?
    var voci: [String]
    var id: String { titolo ?? "" }
}

extension Libreria {
    /// Divide per mese, nell'ordine in cui arrivano.
    func perMese(_ v: [String]) -> [Sezione] {
        var ordine: [String] = [], g: [String: [String]] = [:]
        for id in v {
            let t = voce(id)?.data.map { d in let c = calendario.dateComponents([.year, .month], from: d); return "\(Formati.mese(c.month!)) \(c.year!)" } ?? "Senza data"
            if g[t] == nil { ordine.append(t) }
            g[t, default: []].append(id)
        }
        return ordine.map { Sezione(titolo: $0, voci: g[$0]!) }
    }
}

/// Griglia con scelta multipla e le azioni in fondo. La usano le categorie, gli screenshot e la ricerca.
struct GrigliaScelta<Testa: View>: View {
    enum Modo { case foto, video, live }
    var sezioni: [Sezione]
    var modo = Modo.foto
    /// Il mazzo per scorrerle una alla volta; nella ricerca il comando sta in alto, perché in basso c'è il campo di testo.
    var mazzo: Mazzo.Origine?
    var etichetta: (String) -> String? = { _ in nil }
    @ViewBuilder var testa: Testa
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @State private var scelte = Set<String>()
    /// Mentre un dito attraversa la griglia: da dove è partito, com'erano le scelte prima e se sta aggiungendo o togliendo.
    @State private var passata: (voci: [String], da: Int, a: Int, prima: Set<String>, aggiunge: Bool)?
    @State private var larghezza: CGFloat = 0
    @State private var lavora = false
    @State private var guaio: String?
    @State private var esito: Libreria.Pulizia?
    @State private var comprimi: Voluti?
    @State private var progresso: (fatte: Int, totale: Int)?
    @State private var liberati: Int64?
    /// Fra le foto scelte ci sono tutte le copie di una stessa immagine: prima si chiede.
    @State private var senzaCopia: [String]?

    private struct Voluti: Identifiable { let id = UUID(); var video: [String] }

    var body: some View {
        let voci = sezioni.flatMap(\.voci), s = voci.filter(scelte.contains)
        ScrollView {
            if voci.isEmpty {
                ContentUnavailableView("Tutto a posto", systemImage: "checkmark", description: Text("Qui non c'è più niente da rivedere.")).padding(.top, 120)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    testa
                    ForEach(sezioni) { x in
                        if let t = x.titolo { intestazione(t, x) }
                        griglia(x.voci)
                    }
                }.padding(.bottom, 12)
            }
        }
        .safeAreaBar(edge: .bottom) { if !voci.isEmpty, mazzo != nil || !s.isEmpty { piede(s) } }
        .toolbar {
            if !voci.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { Button(s.count == voci.count ? "Deseleziona" : "Seleziona") { withAnimation(.quieta) { scelte = s.count == voci.count ? [] : Set(voci) } }.tint(.primary).accessibilityLabel(s.count == voci.count ? "Deseleziona tutto" : "Seleziona tutto").accessibilityIdentifier("tutte") }
            }
        }
        .fullScreenCover(item: $esito) { e in Fatto(pulizia: e) { esito = nil } }
        .sheet(item: $comprimi) { SchermataComprimi(ids: $0.video).presentationBackground(Color(.systemBackground)) }
        .alert("Elimini tutte le copie", isPresented: Binding(get: { senzaCopia != nil }, set: { if !$0 { senzaCopia = nil } }), presenting: senzaCopia) { ids in
            Button("Tienine una") { let r = Set(libreria.persi(ids, soloCopie: true).map(\.migliore)); libreria.correggi(Array(r), .tieni); scelte.subtract(r); elimina(ids.filter { !r.contains($0) }, chiedi: false) }
            Button("Elimina tutte", role: .destructive) { elimina(ids, chiedi: false) }
            Button("Annulla", role: .cancel) {}
        } message: { ids in
            let n = libreria.persi(ids, soloCopie: true).count
            Text(n == 1 ? "Di una foto non resterebbe nessuna copia." : "Di \(Formati.numero(n)) foto non resterebbe nessuna copia.")
        }
        .alert("Operazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        .alert("Fatto", isPresented: Binding(get: { liberati != nil }, set: { if !$0 { liberati = nil } })) { Button("OK") {} } message: { Text("Ora sono foto normali e pesano \(Formati.byte(liberati ?? 0)) in meno. Le Live Photo originali sono in Eliminati di recente.") }
    }

    private func intestazione(_ t: String, _ x: Sezione) -> some View {
        let tutte = x.voci.allSatisfy(scelte.contains)
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(t).font(.headline)
                if let s = x.sotto { Text(s).font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            Button(tutte ? "Deseleziona" : "Seleziona") { withAnimation(.quieta) { if tutte { scelte.subtract(x.voci) } else { scelte.formUnion(x.voci) } } }.font(.subheadline).accessibilityIdentifier("seleziona-\(t)")
        }.padding(.horizontal, Misure.margine).padding(.top, 20).padding(.bottom, 10)
    }

    private func griglia(_ v: [String]) -> some View {
        let colonne = modo == .video ? 2 : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Misure.fessura), count: colonne), spacing: Misure.fessura) {
            ForEach(v, id: \.self) { id in
                Casella(id: id, stato: scelte.contains(id) ? .scelta : .libera, etichetta: etichetta(id)) {
                    Vibra.tieni()
                    if scelte.remove(id) == nil { scelte.insert(id) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { larghezza = $0 }
        .gesture(DitoCheSceglie(mosso: { p in
            // Le caselle sono quadrate: dalla posizione si ricava quale c'è sotto il dito.
            let lato = (larghezza - Misure.fessura * CGFloat(colonne - 1)) / CGFloat(colonne) + Misure.fessura
            guard lato > 1 else { return }
            let i = min(v.count - 1, max(0, Int(max(0, p.y) / lato) * colonne + min(colonne - 1, max(0, Int(p.x / lato)))))
            if passata == nil { passata = (v, i, -1, scelte, !scelte.contains(v[i])) }
            guard var x = passata, x.voci == v, x.a != i else { return }
            x.a = i; passata = x; Vibra.soglia()
            let tratto = v[min(x.da, i)...max(x.da, i)]
            scelte = x.aggiunge ? x.prima.union(tratto) : x.prima.subtracting(tratto)
        }, fine: { passata = nil }))
    }

    @ViewBuilder private func piede(_ s: [String]) -> some View {
        let n = libreria.conta(s), p = libreria.peso(s)
        VStack(spacing: 10) {
            if let progresso {
                ProgressView(value: Double(progresso.fatte), total: Double(max(1, progresso.totale)))
                Text("\(progresso.fatte) di \(progresso.totale)").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            } else if modo == .live {
                let b = s.reduce(Int64(0)) { $0 + (libreria.voce($1)?.movimento ?? 0) }
                PulsanteGrande(s.isEmpty ? "Scegli le Live Photo" : "Togli il movimento, \(Formati.byte(b))", lavora: lavora) { fermaLive(s) }.disabled(s.isEmpty)
            } else if s.isEmpty, let mazzo {
                PulsanteGrande("Scorri una alla volta") { guida.mazzo = Mazzo(mazzo, libreria) }.accessibilityIdentifier("scorri-categoria")
            } else {
                // Un solo pulsante pieno per volta: con i video la scelta che non fa perdere niente è comprimere.
                if modo == .video {
                    HStack(spacing: 10) {
                        PulsanteSecondario("Elimina, \(Formati.byte(p.byte))", ruolo: .destructive) { elimina(s) }.disabled(lavora).accessibilityIdentifier("griglia-elimina")
                        PulsanteGrande("Comprimi", lavora: lavora) { comprimi = Voluti(video: s) }.accessibilityIdentifier("comprimi")
                    }
                } else {
                    PulsanteGrande("Elimina \(Formati.elementi(foto: n.foto, video: n.video)), \(Formati.byte(p.byte))", ruolo: .destructive, lavora: lavora) { elimina(s) }.accessibilityIdentifier("griglia-elimina")
                }
            }
        }.padding(.horizontal, Misure.margine).padding(.vertical, 8)
    }

    private func elimina(_ ids: [String], chiedi: Bool = true) {
        if chiedi, !libreria.persi(ids, soloCopie: true).isEmpty { senzaCopia = ids; return }
        lavora = true
        Task {
            defer { lavora = false }
            do { if let p = try await libreria.elimina(ids) { Vibra.riuscito(); scelte = []; esito = p } } catch { guaio = error.localizedDescription }
        }
    }

    private func fermaLive(_ ids: [String]) {
        lavora = true; progresso = (0, ids.count)
        Task {
            defer { lavora = false; progresso = nil }
            do {
                let b = try await LiveInFoto.converti(ids.compactMap { libreria.asset[$0] }) { progresso = ($0, ids.count) }
                guard b > 0 else { return }
                Preferenze.condivise.totali.compressi += b
                Vibra.riuscito(); scelte = []; liberati = b
            } catch { guaio = error.localizedDescription }
        }
    }
}

/// Come in Foto: trascinando di lato sulla griglia si scelgono più foto di fila, in verticale si continua a scorrere.
private struct DitoCheSceglie: UIGestureRecognizerRepresentable {
    var mosso: (CGPoint) -> Void
    var fine: () -> Void

    final class Guardia: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return false }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y) * 1.4
        }
        /// Chi scorre aspetta un istante di sapere se il dito va di lato. Dal bordo dello schermo si torna sempre indietro.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool { o is UIPanGestureRecognizer && !(o is UIScreenEdgePanGestureRecognizer) }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Guardia { Guardia() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1; g.delegate = context.coordinator
        return g
    }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        switch g.state {
        case .began, .changed: mosso(context.converter.localLocation)
        case .ended, .cancelled, .failed: fine()
        default: break
        }
    }
}
