import SwiftUI
import Nucleo

struct SchermataMazzo: View {
    @State var mazzo: Mazzo
    @Environment(Libreria.self) private var libreria
    @Environment(Preferenze.self) private var prefs
    @Environment(\.dismiss) private var chiudi
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var nastro = Nastro()
    @State private var spazio = CGSize(width: 1, height: 1)
    @State private var preso = false
    @State private var oltre: Scelta?
    @State private var scelta: String?
    @State private var info: Voluta?
    @State private var comprimi: Voluta?
    @State private var cestino = false
    /// I comandi che non stanno in fondo: si aprono con «Altro».
    @State private var piu = false
    /// Il gruppo che si sta per eliminare per intero: prima si chiede.
    @State private var intero: Gruppo?
    @State private var condividi: Condiviso?
    /// L'originale può dover arrivare da iCloud: intanto il comando lo dice.
    @State private var preparo = false
    @State private var attesa: Task<Void, Never>?
    @State private var zooma = false
    /// Con due dita il trascinamento già iniziato si annulla fino al prossimo tocco.
    @State private var annullato = false

    var body: some View {
        ZStack {
            // Finito il mazzo, il riepilogo entra come se fosse la foto dopo.
            if mazzo.finito {
                FineMazzo(mazzo: mazzo, prosegui: { m in withAnimation(movimento) { mazzo = m; nastro.riparti() } }, indietro: annulla) { chiudi() }.id(mazzo.id).transition(fermo ? .opacity : .move(edge: .trailing))
            } else {
                VStack(spacing: 0) {
                    testa
                    Titolo(mazzo.parola, alta: Misure.mazzo)
                    if let t = mazzo.traguardo { Avanzamento(quota: Double(mazzo.liberati) / Double(max(1, t))).accessibilityHidden(true) }
                    GeometryReader { g in
                        carte(g.size).frame(width: g.size.width, height: g.size.height).contentShape(.rect).gesture(gesto(g.size))
                            .overlay(alignment: .bottom) { if let g = gruppo { Scatti(gruppo: g, scelta: $scelta).padding(.bottom, 8).id(g.id).transition(.opacity) } }
                            .onAppear { spazio = g.size }.onChange(of: g.size) { spazio = g.size }
                    }.zIndex(1)
                    comandi
                    lastre.zIndex(2)
                }.transition(fermo ? .opacity : .move(edge: .leading))
            }
        }
        .animation(movimento, value: mazzo.finito)
        .foregroundStyle(Color.inchiostro).tint(.inchiostro).background(Color.carta.ignoresSafeArea())
        // La chiusura trascinando in giù si confonderebbe con lo swipe: c'è il comando.
        .interactiveDismissDisabled()
        .onAppear {
            Vibra.prepara(); prepara()
            #if DEBUG
            // Un valore che comincia con il meno non passa fra gli argomenti di avvio: per la sinistra c'è un nome suo.
            let d = UserDefaults.standard.double(forKey: "trascinaDestra") - UserDefaults.standard.double(forKey: "trascinaSinistra")
            if d != 0 { nastro.prendi(); nastro.segui(CGSize(width: d, height: 0), CGSize(width: Misure.larghezza, height: 600)) }
            #endif
        }
        .onChange(of: mazzo.indice) { prepara() }
        .onChange(of: mazzo.pronto) { prepara() }
        // Ogni scelta è già al sicuro nell'archivio; qui si segna quale mazzo è aperto.
        .onChange(of: "\(mazzo.id)-\(mazzo.indice)-\(mazzo.pronto)", initial: true) { if mazzo.pronto { mazzo.ripresa.salva() } }
        .onChange(of: libreria.edizione) { mazzo.aggiorna() }
        .onDisappear { attesa?.cancel() }
        .domanda("Eliminare tutte e \(intero?.voci.count ?? 0)?", intero?.stessaImmagine == true ? "Sono copie della stessa foto: di questa non ti resta niente." : "Sono foto dello stesso momento: non te ne resta nessuna.", aperta: Binding(get: { intero != nil }, set: { if !$0 { intero = nil } }),
                 Lastra("Elimina tutte", sotto: "si aggiungono a quelle da rivedere", .rossa, id: "domanda-si") { Vibra.elimina(); manda(.elimina) })
        .opzioni(aperte: $piu, [Opzioni(altro)])
        .foglio($info, id: "informazioni-chiudi") { Informazioni(id: $0.id) }
        .fullScreenCover(isPresented: $cestino, onDismiss: { mazzo.aggiorna() }) { Riepilogo() }
        .fullScreenCover(item: $comprimi) { SchermataComprimi(ids: [$0.id]) }
        .sheet(item: $condividi) { Condivisione(elementi: $0.elementi).presentationDetents([.medium, .large]) }
    }

    private var movimento: Animation { fermo ? .quieta : .spinta }
    private var gruppo: Gruppo? { if case let .gruppo(g)? = mazzo.carta { g } else { nil } }

    /// La foto in primo piano: nei gruppi è quella scelta nella striscia.
    private var mostrata: String? {
        switch mazzo.carta { case let .singola(id)?: id; case let .gruppo(g)?: scelta ?? g.migliore; case nil: nil }
    }

    /// Un video ha i suoi comandi in fondo: una scritta deve stare più su.
    private var comandiSullaFoto: Bool { mostrata.flatMap(libreria.voce)?.video == true }

    private func prepara() {
        scelta = nil
        attesa?.cancel()
        guard prefs.avanzamento > 0, case let .singola(id)? = mazzo.carta else { return }
        // Un video si guarda fino in fondo, se non è lungo.
        let secondi = max(Double(prefs.avanzamento), libreria.voce(id).map { $0.video ? min(30, $0.durata) : 0 } ?? 0)
        attesa = Task {
            try? await Task.sleep(for: .seconds(secondi))
            guard !Task.isCancelled, !preso, !piu, intero == nil, info == nil, comprimi == nil, !cestino, condividi == nil else { return }
            esegui(.tieni)
        }
    }

    // MARK: Le carte

    private func carte(_ s: CGSize) -> some View {
        let f = mazzo.finestra
        let posti = f.map { p, c in
            var alta = s.height
            if case .gruppo = c { alta -= Scatti.alta }
            return Posto(c.id, p, forma: CartaVista.forma(CartaVista.id(c, p == 0 ? scelta : nil), libreria), larga: s.width, alta: alta)
        }
        return FotoInFila(posti: posti, quali: Dictionary(f.map { ($0.carta.id, $0.carta) }, uniquingKeysWith: { a, _ in a }), nastro: nastro, spazio: s, scelta: scelta, targa: targa, zooma: $zooma)
    }

    /// Due parole sulla foto in cima: perché è qui, o perché è quella consigliata.
    private var targa: String? { gruppo.flatMap { Scatti.targa($0, scelta ?? $0.migliore) } ?? mazzo.motivo }

    // MARK: Testa

    private var testa: some View {
        let n = libreria.cestino.count
        return TrePosti {
            Comando("Chiudi") { chiudi() }.accessibilityIdentifier("chiudi")
            Button { info = mostrata.map(Voluta.init) } label: {
                Text([mostrata.flatMap { libreria.voce($0)?.data }?.giornoBreve, conto].compactMap { $0 }.joined(separator: ", ")).font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.75).frame(minHeight: Misure.testata).contentShape(.rect)
            }
            .buttonStyle(Premuta()).accessibilityHint("Mostra le informazioni").accessibilityIdentifier("contatore")
            // Il posto resta anche quando non hai segnato niente: senza, i tre pezzi diventano due e si scrivono addosso.
            HStack { DaRivedere(quante: n) { cestino = true } }
        }.padding(.horizontal, Misure.margine).frame(height: Misure.testata).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var conto: String {
        if let t = mazzo.traguardo { return "\(Formati.byte(mazzo.liberati)) di \(Formati.byte(t))" }
        return "\(Formati.numero(min(mazzo.decise + 1, mazzo.totale))) di \(Formati.numero(mazzo.totale))"
    }

    // MARK: Gesto

    private func gesto(_ s: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if zooma { annullato = true; oltre = nil }
                guard !annullato else { nastro.torna(fermo: fermo); return }
                if !preso { preso = true; attesa?.cancel(); nastro.prendi() }
                nastro.segui(v.translation, s)
                let o = nastro.lascia(.zero, s)
                if o != oltre { oltre = o; if o != nil { Vibra.soglia() } }
            }
            .onEnded { v in
                preso = false; oltre = nil
                if annullato { annullato = false; nastro.torna(fermo: fermo); return }
                guard let o = nastro.lascia(v.velocity, s) else { nastro.torna(v.velocity, fermo: fermo); return }
                esegui(o, v.velocity)
            }
    }

    private func esegui(_ s: Scelta, _ v: CGSize = .zero) {
        guard mazzo.carta != nil else { return }
        // Di un gruppo resta sempre quella in vista. Per eliminarle tutte c'è una voce a parte, che chiede prima.
        if s == .elimina, let g = gruppo { if altre(g) == 0 { nastro.torna(fermo: fermo); intero = g } else { tieniQuesta(g, v) }; return }
        s == .elimina ? Vibra.elimina() : Vibra.tieni()
        manda(s, v)
    }

    private func manda(_ s: Scelta, _ v: CGSize = .zero) {
        guard let c = mazzo.carta else { return }
        mazzo.decidi(s); nastro.avanza(c.id, s, v, spazio, fermo: fermo)
    }

    private func tieniQuesta(_ g: Gruppo, _ v: CGSize = .zero) {
        guard let c = mazzo.carta else { return }
        Vibra.elimina()
        mazzo.tieniSolo(scelta ?? g.migliore); nastro.avanza(c.id, .elimina, v, spazio, fermo: fermo)
    }

    private func annulla() {
        guard mazzo.annullabile else { return }
        Vibra.tieni()
        let torna = mazzo.carte[mazzo.indice - 1].id, finito = mazzo.finito
        let da = mazzo.uscite[torna]
        withAnimation(finito ? movimento : nil) { mazzo.annulla() }
        guard !finito else { nastro.riparti(); return }
        nastro.indietro(torna, da == .sinistra ? .elimina : da == .su ? .dopo : .tieni, spazio, fermo: fermo)
    }

    /// Quante se ne vanno tenendo solo quella mostrata. Le preferite restano comunque.
    private func altre(_ g: Gruppo) -> Int { let q = scelta ?? g.migliore; return g.voci.filter { $0 != q && libreria.voce($0)?.preferita != true }.count }

    // MARK: Comandi

    /// Quello che non è né tenere né eliminare: tornare sulla foto prima, rimandare, e il resto in un foglio. Sempre gli stessi tre, anche nei gruppi.
    private var comandi: some View {
        Fila {
            Button(action: annulla) { VoceFila(testo: "Indietro", simbolo: "arrow.uturn.backward") }.disabled(!mazzo.annullabile).accessibilityHint("Torna alla foto di prima e toglie la scelta fatta").accessibilityIdentifier("annulla")
            Button { esegui(.dopo) } label: { VoceFila(testo: "Decidi dopo", accesa: nastro.versoDopo) }.accessibilityIdentifier("dopo")
            Button { attesa?.cancel(); piu = true } label: { VoceFila(testo: preparo ? "Preparo" : "Altro") }.disabled(preparo).accessibilityLabel(preparo ? "Preparo la foto da condividere" : "Altro").accessibilityIdentifier("altro")
        }.buttonStyle(Premuta())
    }

    private var altro: [Opzione] {
        guard let id = mostrata, let v = libreria.voce(id) else { return [] }
        var x: [Opzione] = []
        // Per un video che vuoi tenere: stesso ricordo, molto meno spazio.
        if v.video { x.append(Opzione("Comprimi", "Il video resta, più leggero") { comprimi = Voluta(id: id) }) }
        x.append(Opzione("Condividi", "Con un messaggio, AirDrop o un'altra app") { preparo = true; Task { condividi = await Condiviso.prepara(id, libreria); preparo = false } })
        x.append(Opzione("Informazioni", "Data, peso e dimensioni") { info = Voluta(id: id) })
        if let g = gruppo { x.append(Opzione("Elimina tutte e \(g.voci.count)", "Di questo gruppo non resta niente") { intero = g }) }
        return x
    }

    /// Le due lastre. Sulle foto singole il numero è quante ne hai segnate finora; in un gruppo è quante se ne vanno adesso. Sotto c'è sempre scritto quale dei due.
    private var lastre: some View {
        let n = libreria.cestino.count, via: Lastra, resta: Lastra
        if let g = gruppo {
            let a = altre(g)
            via = Lastra("Elimina \(a == 0 ? g.voci.count : a)", sotto: a == 0 ? "non ne resta nessuna" : "resta questa", .rossa, id: "elimina") { esegui(.elimina) }
            resta = Lastra("Tieni \(g.voci.count)", sotto: "restano tutte", id: "tieni") { esegui(.tieni) }
        } else {
            let sotto = n == 0 ? "la rivedi alla fine" : n == 1 ? "segnata finora" : "segnate finora"
            via = Lastra(n == 0 ? "Elimina" : "Elimina \(Formati.numero(n))", sotto: sotto, .rossa, id: "elimina", detto: n == 0 ? "Elimina, \(sotto)" : "Elimina, \(Formati.numero(n)) \(sotto)") { esegui(.elimina) }
            resta = Lastra("Tieni", sotto: "resta dov'è", id: "tieni") { esegui(.tieni) }
        }
        return Bilancia(nastro: nastro, via: via, resta: resta)
    }
}

/// Le due lastre sotto il dito. Sta a parte perché segue la molla: si ridisegna lei, non tutta la schermata.
struct Bilancia: View {
    var nastro: Nastro
    var via: Lastra
    var resta: Lastra
    var body: some View { Lastre(via, resta, spinta: nastro.quota.x) }
}

/// Le foto del mazzo, in fila.
private struct FotoInFila: View {
    var posti: [Posto]
    var quali: [String: Mazzo.Carta]
    var nastro: Nastro
    var spazio: CGSize
    var scelta: String?
    var targa: String?
    @Binding var zooma: Bool
    var body: some View {
        Pila(posti: posti, nastro: nastro, spazio: spazio) { p in
            if let c = quali[p.id] {
                CartaVista(carta: c, attiva: p.posizione == 0, scelta: scelta, zooma: $zooma)
                    .overlay(alignment: .topLeading) { if p.posizione == 0, let targa { Targa(targa).padding(12).allowsHitTesting(false).transition(.opacity) } }
            }
        }
    }
}

/// Una foto da mostrare in un foglio.
struct Voluta: Identifiable, Hashable { let id: String }

// MARK: Fine

private struct FineMazzo: View {
    var mazzo: Mazzo
    var prosegui: (Mazzo) -> Void
    var indietro: () -> Void
    var chiudi: () -> Void
    @Environment(Libreria.self) private var libreria
    private enum Finale { case vuoto, tenute, riepilogo }
    /// Si decide una volta sola: dopo l'eliminazione le foto segnate non ci sono più, ma l'esito va mostrato.
    @State private var finale: Finale?

    var body: some View {
        Group { contenuto }.onAppear {
            if finale == nil { finale = mazzo.viste.isEmpty ? .vuoto : mazzo.percorse.contains { libreria.scelta($0) == .elimina } ? .riepilogo : .tenute }
        }
    }

    @ViewBuilder private var contenuto: some View {
        switch finale {
        case nil: Color.clear
        case .vuoto: chiusura(mazzo.origine == .dopo ? "Niente in sospeso" : "Tutto visto", mazzo.origine == .giorno ? "Domani ci saranno altri ricordi." : "Qui non restano foto da decidere.", foto: [])
        case .tenute: chiusura(titoloFine, testoTenute, foto: Array(mazzo.viste.filter { libreria.scelta($0) == .tieni }.suffix(20)))
        case .riepilogo: Riepilogo(sessione: mazzo.percorse, titolo: mazzo.raggiunto ? "Traguardo raggiunto" : mazzo.titolo, indietro: indietro, chiudi: chiudi)
        }
    }

    private func chiusura(_ t: String, _ s: String, foto: [String]) -> some View {
        ScrollView {
            Titolo(t, s)
            if !foto.isEmpty { LazyVGrid(columns: Misure.griglia(4), spacing: Misure.filo) { ForEach(foto, id: \.self) { Foto(id: $0).frame(height: Misure.alto(4)).clipShape(.rect(cornerRadius: Misure.angolo)) } }.padding(.horizontal, Misure.margine) }
        }
        .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
        .fondo {
            let f = seguente
            // Da sola è il comando della pagina; accanto a un'altra è quella di riserva.
            Lastre(Lastra("Chiudi", f == nil && mazzo.origine != .caso ? .piena : .chiara, id: "fine-chiudi", azione: chiudi),
                   f.map { f in Lastra("Continua", sotto: "\(Formati.mese(f.mese.mese)) \(f.mese.anno), \(Formati.numero(f.voci.count - f.decise)) da vedere", id: "fine-continua") { prosegui(Mazzo(.mese(f.mese), libreria)) } }
                       ?? (mazzo.origine == .caso ? Lastra("Altre 30", id: "fine-continua") { prosegui(Mazzo(.caso, libreria)) } : nil))
        }
        .pagina(indietro: mazzo.annullabile ? "Ultima foto" : nil, id: "fine-indietro", torna: indietro)
    }

    /// Il mese più vicino andando indietro che ha ancora qualcosa da vedere.
    private var seguente: Fascia? {
        guard case let .mese(m) = mazzo.origine else { return nil }
        return libreria.fasce.first { $0.mese < m && !$0.finita } ?? libreria.fasce.first { $0.mese != m && !$0.finita }
    }

    private var titoloFine: String {
        if mazzo.origine == .giorno, libreria.serieAttuale > 1 { return "\(libreria.serieAttuale) giorni di fila" }
        return switch mazzo.origine { case .giorno: "Hai finito"; case .mese: "\(mazzo.parola) a posto"; default: "Tutto visto" }
    }

    private var testoTenute: String {
        let t = mazzo.viste.filter { libreria.scelta($0) == .tieni }, d = mazzo.viste.count - t.count
        let n = libreria.conta(t)
        return "Tenute \(Formati.elementi(foto: n.foto, video: n.video))" + (d > 0 ? ", \(Formati.numero(d)) da decidere" : "")
    }
}
