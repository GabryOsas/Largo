import SwiftUI
import Nucleo

/// Una categoria in griglia: scegli tu che cosa eliminare, oppure scorri una foto alla volta.
struct SchermataGriglia: View {
    var categoria: Categoria
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci

    private var modo: GrigliaScelta<Titolone>.Modo { categoria == .live ? .live : categoria == .video || categoria == .registrazioni ? .video : .foto }

    var body: some View {
        let voci = libreria.daRivedere(categoria)
        GrigliaScelta(sezioni: modo == .foto ? libreria.perMese(voci) : [Sezione(titolo: nil, voci: voci)], modo: modo, mazzo: .categoria(categoria), titolo: categoria.titolo, colonne: modo == .video ? 2 : categoria == .difettose || categoria == .live ? 3 : 4, etichetta: etichetta) { Titolone(categoria: categoria, spiegazione: spiegazione) }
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
        case .video, .registrazioni: [v.byte.map { Formati.byte($0) }, Formati.durata(v.durata)].compactMap { $0 }.joined(separator: ", ")
        case .live: Formati.byte(v.movimento)
        case .difettose: switch libreria.analisi(id)?.difetto { case .sfocata: "Sfocata"; case .buia: "Buia"; case .bruciata: "Chiara"; case .vuota: "Vuota"; case nil: nil }
        default: nil
        }
    }
}

/// In cima a una categoria: la stessa parola della riga da cui si arriva, quante sono e perché stanno qui.
struct Titolone: View {
    var categoria: Categoria
    var spiegazione: String?
    @Environment(Libreria.self) private var libreria
    var body: some View {
        let v = libreria.daRivedere(categoria), n = libreria.conta(v)
        let peso = libreria.pesiPronti ? ", \(Formati.byte(libreria.inventario[categoria].byte))" : ""
        Titolo(categoria.parola, "\(Formati.elementi(foto: n.foto, video: n.video))\(peso)" + (spiegazione.map { ". \($0)" } ?? ""))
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

/// Griglia con scelta multipla e le azioni in fondo. La usano le categorie e gli screenshot.
struct GrigliaScelta<Testa: View>: View {
    enum Modo { case foto, video, live }
    var sezioni: [Sezione]
    var modo = Modo.foto
    /// Il mazzo per scorrerle una alla volta.
    var mazzo: Mazzo.Origine
    var titolo: String
    /// Dove sulle foto c'è scritto qualcosa ne bastano tre per riga, altrimenti non si legge.
    var colonne = 4
    var etichetta: (String) -> String? = { _ in nil }
    @ViewBuilder var testa: Testa
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.dismiss) private var esci
    @State private var scelte = Set<String>()
    /// Mentre un dito attraversa la griglia: da dove è partito, com'erano le scelte prima e se sta aggiungendo o togliendo.
    @State private var passata: (voci: [String], da: Int, a: Int, prima: Set<String>, aggiunge: Bool)?
    @State private var lavora = false
    @State private var guaio: String?
    @State private var esito: Esito?
    @State private var comprimi: Voluti?
    @State private var progresso: (fatte: Int, totale: Int)?
    @State private var liberati: Int64?
    /// Fra le foto scelte ci sono tutte le copie di una stessa immagine: prima si chiede.
    @State private var senzaCopia: [String]?

    private struct Voluti: Identifiable { let id = UUID(); var video: [String] }
    private struct Esito: Identifiable { let id = UUID(); var pulizia: Libreria.Pulizia, muro: [UIImage] }

    var body: some View {
        let voci = sezioni.flatMap(\.voci), s = voci.filter(scelte.contains)
        ScrollView {
            if voci.isEmpty { Libero("Tutto libero", "Qui non c'è più niente da rivedere.") } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    testa
                    ForEach(sezioni) { x in
                        if let t = x.titolo { intestazione(t, x) }
                        griglia(x.voci)
                    }
                }.padding(.bottom, 20)
            }
        }
        .scrollIndicators(.hidden)
        .fondo { if !voci.isEmpty { piede(s) } }
        .pagina(titolo, dopo: true, indietro: "Spazio", torna: { esci() }) {
            if !voci.isEmpty { Comando(s.count == voci.count ? "Deseleziona tutto" : "Seleziona tutto") { scelte = s.count == voci.count ? [] : Set(voci) }.accessibilityIdentifier("tutte") }
        }
        .fullScreenCover(item: $esito) { e in Fatto(pulizia: e.pulizia, muro: e.muro) { esito = nil } }
        .fullScreenCover(item: $comprimi) { SchermataComprimi(ids: $0.video) }
        .modifier(SenzaCopia(ids: $senzaCopia, tieni: { ids, r in libreria.correggi(Array(r), .tieni); scelte.subtract(r); elimina(ids.filter { !r.contains($0) }, chiedi: false) }) { elimina($0, chiedi: false) })
        .guaio("Operazione non riuscita", $guaio)
        .avviso("Fatto", "Ora sono foto normali e pesano \(Formati.byte(liberati ?? 0)) in meno. Le Live Photo originali sono in Eliminati di recente.", aperto: Binding(get: { liberati != nil }, set: { if !$0 { liberati = nil } }))
    }

    private func intestazione(_ t: String, _ x: Sezione) -> some View {
        let tutte = x.voci.allSatisfy(scelte.contains)
        // Con un mese solo basta il comando in cima.
        return TitoloSezione(t, x.sotto) { if sezioni.count > 1 { Tasto(tutte ? "Deseleziona" : "Seleziona") { if tutte { scelte.subtract(x.voci) } else { scelte.formUnion(x.voci) } }.accessibilityIdentifier("seleziona-\(t)") } }
            .padding(.top, x.id == sezioni.first?.id ? -16 : 0).padding(.bottom, x.sotto == nil ? 2 : 8)
    }

    private func griglia(_ v: [String]) -> some View {
        LazyVGrid(columns: Misure.griglia(colonne), spacing: Misure.filo) {
            ForEach(v, id: \.self) { id in
                // Un video scelto si può anche solo comprimere, e di una Live si toglie il movimento: il segno è rosso solo dove si elimina.
                Casella(id: id, segnata: scelte.contains(id), colonne: colonne, rosso: modo == .foto, etichetta: etichetta(id)) {
                    Vibra.tieni()
                    if scelte.remove(id) == nil { scelte.insert(id) }
                }
            }
        }
        .gesture(DitoCheSceglie(mosso: { p in
            // Le caselle sono tutte uguali: dalla posizione si ricava quale c'è sotto il dito.
            let lato = Misure.lato(colonne) + Misure.filo, alto = Misure.alto(colonne) + Misure.filo
            let i = min(v.count - 1, max(0, Int(max(0, p.y) / alto) * colonne + min(colonne - 1, max(0, Int(p.x / lato)))))
            if passata == nil { passata = (v, i, -1, scelte, !scelte.contains(v[i])) }
            guard var x = passata, x.voci == v, x.a != i else { return }
            x.a = i; passata = x; Vibra.soglia()
            let tratto = v[min(x.da, i)...max(x.da, i)]
            scelte = x.aggiunge ? x.prima.union(tratto) : x.prima.subtracting(tratto)
        }, fine: { passata = nil }))
        .padding(.horizontal, Misure.margine)
    }

    @ViewBuilder private func piede(_ s: [String]) -> some View {
        let n = libreria.conta(s), p = libreria.peso(s)
        if let progresso {
            Striscia {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Foto \(progresso.fatte) di \(progresso.totale)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    Avanzamento(quota: Double(progresso.fatte) / Double(max(1, progresso.totale)))
                }.padding(.vertical, 16)
            }
        } else if modo == .live {
            let b = s.reduce(Int64(0)) { $0 + (libreria.voce($1)?.movimento ?? 0) }
            Lastre(Lastra("Togli il movimento", sotto: s.isEmpty ? "prima tocca le foto qui sopra" : "\(s.count == 1 ? "la foto resta" : "le \(Formati.numero(s.count)) foto restano"), liberi \(Formati.byte(b))", id: "ferma-live", lavora: lavora, spenta: s.isEmpty) { fermaLive(s) })
        } else if s.isEmpty {
            Lastre(Lastra("Una alla volta", sotto: "oppure tocca qui sopra \(modo == .video ? "quelli" : "quelle") da scegliere", id: "scorri-categoria") { guida.mazzo = Mazzo(mazzo, libreria) })
        } else {
            let liberi = "liberi \(Peso.testo(p.byte, esatto: p.esatto))"
            // Con i video la scelta che non fa perdere niente è comprimere: sta accanto a quella che elimina.
            Lastre(Lastra("Elimina \(Formati.numero(s.count))", sotto: liberi, .rossa, id: "griglia-elimina", detto: "Elimina \(Formati.elementi(foto: n.foto, video: n.video)), \(liberi)", lavora: lavora) { elimina(s) },
                   modo == .video ? Lastra("Comprimi", sotto: s.count == 1 ? "resta, più leggero" : "restano, più leggeri", id: "comprimi", spenta: lavora) { comprimi = Voluti(video: s) } : nil)
        }
    }

    private func elimina(_ ids: [String], chiedi: Bool = true) {
        if chiedi, !libreria.persi(ids, soloCopie: true).isEmpty { senzaCopia = ids; return }
        lavora = true
        Task {
            defer { lavora = false }
            do { let muro = await Fatto.muro(ids, libreria); if let p = try await libreria.elimina(ids) { Vibra.riuscito(); scelte = []; esito = Esito(pulizia: p, muro: muro) } } catch { guaio = error.localizedDescription }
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
            // Il dito che parte dal bordo sinistro torna indietro, non sceglie.
            guard p.location(in: nil).x - p.translation(in: nil).x > 24 else { return false }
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

/// Prima di eliminare tutte le copie di una foto si chiede, con il modo per tenerne una.
private struct SenzaCopia: ViewModifier {
    @Binding var ids: [String]?
    var tieni: ([String], Set<String>) -> Void
    var elimina: ([String]) -> Void
    @Environment(Libreria.self) private var libreria
    func body(content: Content) -> some View {
        let tutte = ids ?? [], persi = tutte.isEmpty ? [] : libreria.persi(tutte, soloCopie: true)
        content.domanda("Elimini tutte le copie", persi.count == 1 ? "Di una foto non resterebbe nessuna copia." : "Di \(Formati.numero(persi.count)) foto non resterebbe nessuna copia.", aperta: Binding(get: { ids != nil }, set: { if !$0 { ids = nil } }),
            Lastra("Elimina", sotto: "anche l'ultima", .rossa, detto: "Elimina tutte") { elimina(tutte) },
            Lastra("Tieni", sotto: persi.count == 1 ? "una copia" : "una copia di ognuna", detto: "Tienine una") { tieni(tutte, Set(persi.map(\.migliore))) })
    }
}
