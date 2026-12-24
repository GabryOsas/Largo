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
                    if let t = mazzo.traguardo { Avanzamento(quota: Double(mazzo.liberati) / Double(max(1, t))).padding(.horizontal, Misure.margine).accessibilityHidden(true) }
                    GeometryReader { g in
                        Fila(mazzo: mazzo, nastro: nastro, scelta: $scelta, zooma: $zooma, spazio: g.size)
                            .frame(width: g.size.width, height: g.size.height).contentShape(.rect).gesture(gesto(g.size))
                            .onAppear { spazio = g.size }.onChange(of: g.size) { spazio = g.size }
                    }.clipped().padding(.top, 8)
                    if prefs.pulizie < 2 { Text("Niente si elimina finché non confermi.").didascalia().padding(.top, 8) }
                    comandi
                    Bilancia(nastro: nastro, tutte: gruppo != nil, elimina: { esegui(.elimina) }, tieni: { esegui(.tieni) })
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
        .onChange(of: libreria.edizione) { mazzo.aggiorna() }
        .onDisappear { attesa?.cancel() }
        .alert(intero.map { $0.stessaImmagine ? "\($0.voci.count) copie della stessa foto" : "\($0.voci.count) foto simili" } ?? "", isPresented: Binding(get: { intero != nil }, set: { if !$0 { intero = nil } }), presenting: intero) { g in
            Button(frase(g)) { tieniQuesta(g) }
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
        return ZStack {
            Button { info = mostrata.map(Voluta.init) } label: {
                VStack(spacing: 0) {
                    Text(mazzo.motivo ?? mostrata.flatMap { libreria.voce($0)?.data }?.giornoCompleto ?? mazzo.titolo).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.8)
                    Text(conto).font(.footnote.weight(.medium)).monospacedDigit().contentTransition(.numericText())
                }.lineLimit(1).padding(.horizontal, 90).frame(maxWidth: .infinity, minHeight: Misure.testata).contentShape(.rect)
            }
            .buttonStyle(Premuta()).accessibilityHint("Mostra le informazioni").accessibilityIdentifier("contatore")
            HStack {
                Comando("Chiudi") { chiudi() }.accessibilityIdentifier("chiudi")
                Spacer(minLength: 0)
                Comando(n == 0 ? "Rivedi" : "Rivedi \(Formati.numero(n))") { cestino = true }.disabled(n == 0)
                    .accessibilityLabel("Rivedi le \(n) da eliminare").accessibilityIdentifier("apri-cestino")
            }.padding(.horizontal, Misure.margine)
        }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
        // Di un gruppo si crede facilmente che ne resti una: prima di segnarle tutte si chiede.
        if s == .elimina, let g = gruppo { nastro.torna(fermo: fermo); intero = g; return }
        s == .elimina ? Vibra.elimina() : Vibra.tieni()
        manda(s, v)
    }

    private func manda(_ s: Scelta, _ v: CGSize = .zero) {
        guard let c = mazzo.carta else { return }
        mazzo.decidi(s); nastro.avanza(c.id, s, v, spazio, fermo: fermo)
    }

    private func tieniQuesta(_ g: Gruppo) {
        guard let c = mazzo.carta else { return }
        Vibra.elimina()
        mazzo.tieniSolo(scelta ?? g.migliore); nastro.avanza(c.id, .tieni, .zero, spazio, fermo: fermo)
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
    private func frase(_ g: Gruppo) -> String { let n = altre(g); return n == 0 ? "Tieni questa" : n == 1 ? "Tieni questa, elimina l'altra" : "Tieni questa, elimina le altre \(n)" }

    // MARK: Comandi

    /// Quello che non è né tenere né eliminare. In un gruppo c'è la scelta che serve di più: questa resta, le altre no.
    private var comandi: some View {
        HStack(spacing: 8) {
            Comando("Annulla", azione: annulla).disabled(!mazzo.annullabile).accessibilityIdentifier("annulla")
            Spacer(minLength: 0)
            if let g = gruppo {
                Comando(frase(g)) { tieniQuesta(g) }.minimumScaleFactor(0.8).accessibilityIdentifier("tieni-solo")
            } else {
                Comando("Dopo") { esegui(.dopo) }.accessibilityIdentifier("dopo")
                Spacer(minLength: 0)
                altro
            }
        }.padding(.horizontal, Misure.margine).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var altro: some View {
        Menu {
            if let id = mostrata, let v = libreria.voce(id) {
                // Per un video che vuoi tenere: stesso ricordo, molto meno spazio.
                if v.video { Button("Comprimi") { comprimi = Voluta(id: id) } }
                Button("Condividi") { preparo = true; Task { condividi = await Condiviso.prepara(id, libreria); preparo = false } }
                Button("Informazioni") { info = Voluta(id: id) }
            }
        } label: { Text(preparo ? "Preparo" : "Altro").comando(!preparo) }
            .buttonStyle(.plain).disabled(preparo)
    }
}

/// Due lastre che si dividono il fondo dello schermo: mentre trascini, quella che stai scegliendo si allarga e stringe l'altra.
struct Bilancia: View {
    var nastro: Nastro
    var tutte = false
    var via = "Elimina"
    var elimina: () -> Void
    var tieni: () -> Void
    var body: some View {
        let w = Misure.larghezza * nastro.quota.x
        HStack(spacing: 0) {
            lato(tutte ? "Elimina tutte" : via, w, .via, .white, elimina).accessibilityIdentifier("elimina")
            lato(tutte ? "Tieni tutte" : "Tieni", Misure.larghezza - w, .lastra, .sullaLastra, tieni).accessibilityIdentifier("tieni")
        }
    }
    private func lato(_ t: String, _ w: CGFloat, _ fondo: Color, _ sopra: Color, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) {
            Parola(t).fill(sopra).frame(width: max(0, w - Misure.margine * 2), height: Misure.lettereLastra).padding(.leading, Misure.margine).frame(width: w, height: Misure.lastra, alignment: .leading).contentShape(.rect)
        }.buttonStyle(Premuta()).background(fondo).accessibilityLabel(t)
    }
}

/// La foto in vista, quella accanto e il varco fra le due.
private struct Fila: View {
    var mazzo: Mazzo
    var nastro: Nastro
    @Binding var scelta: String?
    @Binding var zooma: Bool
    var spazio: CGSize
    @Environment(Libreria.self) private var libreria

    var body: some View {
        let f = mazzo.finestra, v = nastro.accanto(f.first { $0.posizione == 1 }?.carta.id, spazio)
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(f, id: \.carta.id) { p, c in
                CartaVista(carta: c, attiva: p == 0, scelta: p == 0 ? $scelta : .constant(nil), zooma: $zooma, spazio: spazio)
                    .offset(p == 0 ? CGSize(width: nastro.x.x, height: nastro.y.x) : v?.dove ?? .zero)
                    // La prossima foto è già pronta, ma si vede solo quando il nastro la porta dentro.
                    .opacity(p == 0 || c.id == v?.vicina ? 1 : 0)
                    .allowsHitTesting(p == 0).accessibilityHidden(p != 0)
            }
            if let v { varco(v, questa: alta(f.first { $0.posizione == 0 }?.carta), quella: alta(f.first { $0.carta.id == v.vicina }?.carta)) }
        }
    }

    private func alta(_ c: Mazzo.Carta?) -> CGRect? { c.map { CartaVista.cornice($0, scelta, spazio, libreria) } }

    @ViewBuilder private func varco(_ v: Nastro.Vista, questa: CGRect?, quella: CGRect?) -> some View {
        let a = questa ?? quella ?? CGRect(origin: .zero, size: spazio), b = quella ?? a, colore = v.scelta == .elimina ? Color.via : .inchiostro
        if nastro.asse == .lato {
            // Le lettere passano dall'altezza di una foto a quella dell'altra mentre il nastro scorre.
            let k = min(1, max(0, 1 - (abs(nastro.x.x) - Nastro.varco(spazio)) / spazio.width)), alto = a.height * k + b.height * (1 - k), centro = a.midY * k + b.midY * (1 - k)
            Varco(testo: v.scelta == .elimina ? "Elimina" : "Tieni", colore: colore, aperto: v.aperto, alto: alto)
                .offset(x: v.lato > 0 ? spazio.width + nastro.x.x : nastro.x.x - v.aperto, y: centro - alto / 2)
        } else {
            let m = min(9, v.aperto * 0.1)
            Parola("Dopo", tira: 9).fill(colore).frame(width: Misure.piena, height: max(0, v.aperto - m * 2))
                .offset(x: Misure.margine, y: v.lato > 0 ? a.maxY + nastro.y.x + m : a.minY + nastro.y.x - v.aperto + m).accessibilityHidden(true)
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
            if finale == nil { finale = mazzo.viste.isEmpty ? .vuoto : mazzo.viste.contains { libreria.scelta($0) == .elimina } ? .riepilogo : .tenute }
        }
    }

    @ViewBuilder private var contenuto: some View {
        switch finale {
        case nil: Color.clear
        case .vuoto: chiusura(mazzo.origine == .dopo ? "Niente in sospeso" : "Tutto visto", mazzo.origine == .giorno ? "Domani ci saranno altri ricordi." : "Qui non restano foto da decidere.", foto: [])
        case .tenute: chiusura(titoloFine, testoTenute, foto: Array(mazzo.viste.filter { libreria.scelta($0) == .tieni }.suffix(3)))
        case .riepilogo: Riepilogo(sessione: mazzo.viste, titolo: mazzo.raggiunto ? "Traguardo raggiunto" : mazzo.titolo, indietro: indietro, chiudi: chiudi)
        }
    }

    private func chiusura(_ t: String, _ s: String, foto: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Scritta(testo: t, larga: Misure.piena, alta: t.contains(" ") ? Misure.lettereGrandi * 1.2 : Misure.lettereGrandi, minima: Misure.stretta * 1.5).padding(.horizontal, Misure.margine).padding(.top, 20)
            Text(s).font(.title3.weight(.medium)).padding(.horizontal, Misure.margine).padding(.top, 16).accessibilityLabel("\(t). \(s)")
            if !foto.isEmpty { HStack(spacing: 0) { ForEach(foto, id: \.self) { Foto(id: $0).aspectRatio(0.75, contentMode: .fit) } }.padding(.top, 28) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondo {
            HStack(spacing: 0) {
                Lastra("Chiudi", secondaria: true, azione: chiudi).accessibilityIdentifier("fine-chiudi")
                if let f = seguente { Lastra("\(Formati.mese(f.mese.mese))\(f.mese.anno == annoOra ? "" : " \(f.mese.anno)")") { prosegui(Mazzo(.mese(f.mese), libreria)) }.accessibilityLabel("Continua con \(Formati.mese(f.mese.mese).minuscola)").accessibilityIdentifier("fine-continua") }
                else if mazzo.origine == .caso { Lastra("Altre 30") { prosegui(Mazzo(.caso, libreria)) }.accessibilityIdentifier("fine-continua") }
            }
        }
        .pagina(destra: { if !mazzo.viste.isEmpty { Comando("Annulla l'ultima", azione: indietro) } })
    }

    private var annoOra: Int { if case let .mese(m) = mazzo.origine { m.anno } else { 0 } }

    /// Il mese più vicino andando indietro che ha ancora qualcosa da vedere.
    private var seguente: Fascia? {
        guard case let .mese(m) = mazzo.origine else { return nil }
        return libreria.fasce.first { $0.mese < m && !$0.finita } ?? libreria.fasce.first { $0.mese != m && !$0.finita }
    }

    private var titoloFine: String {
        if mazzo.origine == .giorno, libreria.serieAttuale > 1 { return "\(libreria.serieAttuale) giorni di fila" }
        return switch mazzo.origine { case .giorno: "Per oggi hai finito"; case .mese: "\(mazzo.titolo) a posto"; default: "Tutto visto" }
    }

    private var testoTenute: String {
        let t = mazzo.viste.filter { libreria.scelta($0) == .tieni }, d = mazzo.viste.count - t.count
        let n = libreria.conta(t)
        return "Tenute \(Formati.elementi(foto: n.foto, video: n.video))" + (d > 0 ? ", \(Formati.numero(d)) da decidere" : "")
    }
}
