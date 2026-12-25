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
                    if let t = mazzo.traguardo { Avanzamento(quota: Double(mazzo.liberati) / Double(max(1, t))).padding(.horizontal, Misure.margine).padding(.top, 4).accessibilityHidden(true) }
                    GeometryReader { g in
                        Fila(mazzo: mazzo, nastro: nastro, scelta: $scelta, zooma: $zooma, spazio: g.size)
                            .frame(width: g.size.width, height: g.size.height).contentShape(.rect).gesture(gesto(g.size))
                            .onAppear { spazio = g.size }.onChange(of: g.size) { spazio = g.size }
                    }.clipped().padding(.top, 8)
                    .overlay(alignment: .bottom) {
                        // Solo le prime volte, e solo finché non hai scelto: sta sopra la foto e non sposta niente.
                        if prefs.pulizie < 2, mazzo.viste.isEmpty, gruppo == nil { Targa("Niente si elimina finché non confermi").padding(.bottom, comandiSullaFoto ? 64 : 14).allowsHitTesting(false).transition(.opacity) }
                    }
                    comandi.padding(.top, 12)
                    Bilancia(nastro: nastro, via: gruppo.map { altre($0) == 0 ? "Elimina" : "Elimina \(altre($0))" } ?? "Elimina", sottoVia: gruppo.map { altre($0) == 0 ? "tutte e \($0.voci.count)" : "resta questa" }, sottoTieni: gruppo.map { "restano tutte e \($0.voci.count)" },
                             elimina: { esegui(.elimina) }, tieni: { esegui(.tieni) }).padding(.top, Misure.varco).padding(.bottom, 4)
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
        .alert(intero.map { $0.stessaImmagine ? "\($0.voci.count) copie della stessa foto" : "\($0.voci.count) foto simili" } ?? "", isPresented: Binding(get: { intero != nil }, set: { if !$0 { intero = nil } }), presenting: intero) { g in
            Button("Elimina tutte e \(g.voci.count)", role: .destructive) { Vibra.elimina(); manda(.elimina) }
            Button("Annulla", role: .cancel) {}
        } message: { g in
            Text(g.stessaImmagine ? "Eliminandole tutte, di questa foto non ti resta niente." : "Eliminandole tutte, di questo momento non ti resta nessuna foto.")
        }
        .sheet(item: $info) { Informazioni(id: $0.id).presentationDetents([.medium, .large]) }
        .fullScreenCover(isPresented: $cestino, onDismiss: { mazzo.aggiorna() }) { Riepilogo() }
        .sheet(item: $comprimi) { SchermataComprimi(ids: [$0.id]) }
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
            guard !Task.isCancelled, !preso, info == nil, comprimi == nil, !cestino, condividi == nil else { return }
            esegui(.tieni)
        }
    }

    // MARK: Testa

    private var testa: some View {
        let n = libreria.cestino.count
        return TrePosti {
            Comando("Chiudi") { chiudi() }.accessibilityIdentifier("chiudi")
            Button { info = mostrata.map(Voluta.init) } label: {
                VStack(spacing: 0) {
                    Text(mazzo.motivo ?? mostrata.flatMap { libreria.voce($0)?.data }?.giornoBreve ?? mazzo.titolo).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.8)
                    Text(conto).font(.footnote.weight(.medium)).monospacedDigit().contentTransition(.numericText())
                }.lineLimit(1).frame(minHeight: Misure.testata).contentShape(.rect)
            }
            .buttonStyle(Premuta()).accessibilityHint("Mostra le informazioni").accessibilityIdentifier("contatore")
            // Il posto resta anche quando non hai segnato niente: senza, i tre pezzi diventano due e si scrivono addosso.
            HStack { DaRivedere(quante: n) { cestino = true } }
        }.padding(.horizontal, Misure.margine).dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
        let ora = mazzo.carta?.id, torna = mazzo.carte[mazzo.indice - 1].id, finito = mazzo.finito
        let da = mazzo.uscite[torna]
        withAnimation(finito ? movimento : nil) { mazzo.annulla() }
        guard !finito, let ora else { nastro.riparti(); return }
        nastro.indietro(ora, da == .sinistra ? .elimina : da == .su ? .dopo : .tieni, spazio, fermo: fermo)
    }

    /// Quante se ne vanno tenendo solo quella mostrata. Le preferite restano comunque.
    private func altre(_ g: Gruppo) -> Int { let q = scelta ?? g.migliore; return g.voci.filter { $0 != q && libreria.voce($0)?.preferita != true }.count }

    // MARK: Comandi

    /// Quello che non è né tenere né eliminare: tornare sulla foto prima, rimandare, e il resto in un menu. Sempre gli stessi tre, anche nei gruppi.
    private var comandi: some View {
        HStack(spacing: Misure.varco) {
            Tasto("Indietro", simbolo: "arrow.uturn.backward", azione: annulla).disabled(!mazzo.annullabile).accessibilityHint("Torna alla foto di prima e toglie la scelta fatta").accessibilityIdentifier("annulla")
            Tasto("Decidi dopo") { esegui(.dopo) }.accessibilityIdentifier("dopo")
            altro.frame(width: 56)
        }.padding(.horizontal, Misure.margine).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var altro: some View {
        Menu {
            if let id = mostrata, let v = libreria.voce(id) {
                // Per un video che vuoi tenere: stesso ricordo, molto meno spazio.
                if v.video { Button("Comprimi", systemImage: "arrow.down.right.and.arrow.up.left") { comprimi = Voluta(id: id) } }
                Button("Condividi", systemImage: "square.and.arrow.up") { preparo = true; Task { condividi = await Condiviso.prepara(id, libreria); preparo = false } }
                Button("Informazioni", systemImage: "info.circle") { info = Voluta(id: id) }
                if let g = gruppo { Button("Elimina tutte e \(g.voci.count)", systemImage: "trash", role: .destructive) { intero = g } }
            }
        } label: { Tasto.Scritta(testo: "", simbolo: preparo ? "hourglass" : "ellipsis") }
            .buttonStyle(.plain).disabled(preparo).accessibilityLabel(preparo ? "Preparo la foto da condividere" : "Altro").accessibilityIdentifier("altro")
    }
}

/// I due comandi in fondo. Mentre trascini, quello che stai scegliendo si allarga con la sua parola; l'altro cede un po' di posto ma resta sempre intero e leggibile.
struct Bilancia: View {
    var nastro: Nastro
    var via = "Elimina"
    /// Nei gruppi, che cosa succede alle altre.
    var sottoVia: String?
    var sottoTieni: String?
    var elimina: () -> Void
    var tieni: () -> Void
    var body: some View {
        let tutto = Misure.piena - Misure.varco, q = min(0.6, max(0.4, 0.5 + (nastro.quota.x - 0.5) * 0.3))
        HStack(spacing: Misure.varco) {
            lato(via, sottoVia, tutto * q, q * 2, .via, .white, elimina).accessibilityIdentifier("elimina")
            lato("Tieni", sottoTieni, tutto * (1 - q), (1 - q) * 2, .lastra, .sullaLastra, tieni).accessibilityIdentifier("tieni")
        }
    }
    private func lato(_ t: String, _ s: String?, _ w: CGFloat, _ spinta: CGFloat, _ fondo: Color, _ sopra: Color, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) {
            Lastra.Scritta(testo: t, sotto: s, colore: sopra, spinta: max(1, spinta)).frame(width: w, height: Misure.lastra).background(fondo, in: .rect(cornerRadius: Misure.angolo)).contentShape(.rect(cornerRadius: Misure.angolo))
        }.buttonStyle(Premuta()).accessibilityLabel([t, s].compactMap { $0 }.joined(separator: ", "))
    }
}

/// La foto in vista e quella accanto.
private struct Fila: View {
    var mazzo: Mazzo
    var nastro: Nastro
    @Binding var scelta: String?
    @Binding var zooma: Bool
    var spazio: CGSize
    @Environment(Libreria.self) private var libreria

    /// Che cosa c'è scritto sulla foto che se ne va: di un gruppo si dice quante.
    private func via(_ c: Mazzo.Carta, _ scelta: String?) -> String {
        guard case let .gruppo(g) = c else { return "Elimina" }
        // Già decisa: si conta quello che è stato segnato davvero.
        let segnate = g.voci.filter { libreria.scelta($0) == .elimina }.count, q = scelta ?? g.migliore
        let n = segnate > 0 ? segnate : g.voci.filter { $0 != q && libreria.voce($0)?.preferita != true }.count
        return n == 0 ? "Elimina" : "Elimina \(n)"
    }

    var body: some View {
        let f = mazzo.finestra, v = nastro.accanto(f.first { $0.posizione == 1 }?.carta.id, spazio)
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(f, id: \.carta.id) { p, c in
                CartaVista(carta: c, attiva: p == 0, scelta: p == 0 ? $scelta : .constant(nil), zooma: $zooma, spazio: spazio)
                    .overlay(alignment: .top) {
                        if let d = nastro.destino(c.id, inVista: p == 0, spazio) { Destino(scelta: d.scelta, quanto: d.quanto, via: via(c, p == 0 ? scelta : nil)).padding(.horizontal, Misure.margine).frame(height: CartaVista.alta(c, spazio)) }
                    }
                    .offset(p == 0 ? CGSize(width: nastro.x.x, height: nastro.y.x) : v?.dove ?? .zero)
                    // La prossima foto è già pronta, ma si vede solo quando il nastro la porta dentro.
                    .opacity(p == 0 || c.id == v?.vicina ? 1 : 0)
                    .allowsHitTesting(p == 0).accessibilityHidden(p != 0)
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
        case .tenute: chiusura(titoloFine, testoTenute, foto: Array(mazzo.viste.filter { libreria.scelta($0) == .tieni }.suffix(9)))
        case .riepilogo: Riepilogo(sessione: mazzo.percorse, titolo: mazzo.raggiunto ? "Traguardo raggiunto" : mazzo.titolo, indietro: indietro, chiudi: chiudi)
        }
    }

    private func chiusura(_ t: String, _ s: String, foto: [String]) -> some View {
        let continua = seguente != nil || mazzo.origine == .caso
        return ScrollView {
            Titolo(t, s)
            if !foto.isEmpty { LazyVGrid(columns: Misure.griglia(3), spacing: Misure.filo) { ForEach(foto, id: \.self) { Foto(id: $0).aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: Misure.angoloFoto)) } }.padding(.horizontal, Misure.margine) }
        }
        .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
        .fondo {
            if let f = seguente { Lastra("Continua", sotto: "\(Formati.mese(f.mese.mese)) \(f.mese.anno), \(Formati.numero(f.voci.count - f.decise)) da vedere") { prosegui(Mazzo(.mese(f.mese), libreria)) }.accessibilityIdentifier("fine-continua") }
            else if mazzo.origine == .caso { Lastra("Altre 30") { prosegui(Mazzo(.caso, libreria)) }.accessibilityIdentifier("fine-continua") }
            // Da solo è il comando della pagina; accanto a un altro è quello di riserva.
            if continua { Tasto("Chiudi", azione: chiudi).accessibilityIdentifier("fine-chiudi") } else { Lastra("Chiudi", azione: chiudi).accessibilityIdentifier("fine-chiudi") }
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
        return switch mazzo.origine { case .giorno: "Hai finito"; case .mese: "\(mazzo.titolo) a posto"; default: "Tutto visto" }
    }

    private var testoTenute: String {
        let t = mazzo.viste.filter { libreria.scelta($0) == .tieni }, d = mazzo.viste.count - t.count
        let n = libreria.conta(t)
        return "Tenute \(Formati.elementi(foto: n.foto, video: n.video))" + (d > 0 ? ", \(Formati.numero(d)) da decidere" : "")
    }
}
