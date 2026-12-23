import SwiftUI
import Nucleo

struct SchermataMazzo: View {
    @State var mazzo: Mazzo
    @Environment(Libreria.self) private var libreria
    @Environment(Preferenze.self) private var prefs
    @Environment(\.dismiss) private var chiudi
    @Environment(\.accessibilityReduceMotion) private var fermo
    /// L'aspetto scelto per l'app: il mazzo è sempre scuro, il riepilogo no.
    @Environment(\.colorScheme) private var aspetto
    @State private var trascina = CGSize.zero
    @State private var presaInAlto = true
    @State private var oltre: Mazzo.Verso?
    @State private var scelta: String?
    @State private var info: Voluta?
    @State private var comprimi: Voluta?
    @State private var cestino = false
    /// Il gruppo che si sta per eliminare per intero: prima si chiede.
    @State private var intero: Gruppo?
    @State private var condividi: Condiviso?
    /// L'originale può dover arrivare da iCloud: intanto il pulsante lo dice.
    @State private var preparo = false
    @State private var attesa: Task<Void, Never>?
    @State private var zooma = false
    /// Con due dita il trascinamento già iniziato si annulla fino al prossimo tocco.
    @State private var annullato = false

    var body: some View {
        ZStack {
            Fondale(id: mostrata)
            if mazzo.finito {
                FineMazzo(mazzo: mazzo, aspetto: aspetto, prosegui: { m in withAnimation(.quieta) { mazzo = m } }) { chiudi() }.id(mazzo.id).transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    testa.padding(.horizontal, 16).padding(.top, 4)
                    if let t = mazzo.traguardo { traguardo(t).padding(.horizontal, 20).padding(.top, 12) }
                    carte.padding(.vertical, 14)
                    comandi.padding(.horizontal, 12)
                    if prefs.pulizie < 2 { Text("Niente si elimina finché non confermi.").font(.footnote).foregroundStyle(.white.opacity(0.7)).padding(.top, 10) }
                }
            }
        }
        .animation(.quieta, value: mazzo.finito)
        .environment(\.colorScheme, .dark).tint(.white)
        // La chiusura trascinando in giù si confonderebbe con lo swipe: c'è il pulsante.
        .interactiveDismissDisabled()
        .onAppear {
            Vibra.prepara(); prepara()
            #if DEBUG
            // Un valore che comincia con il meno non passa fra gli argomenti di avvio: per la sinistra c'è un nome suo.
            trascina.width = UserDefaults.standard.double(forKey: "trascinaDestra") - UserDefaults.standard.double(forKey: "trascinaSinistra")
            #endif
        }
        .onChange(of: mazzo.indice) { prepara() }
        .onChange(of: mazzo.pronto) { prepara() }
        .onChange(of: libreria.edizione) { mazzo.aggiorna() }
        .onDisappear { attesa?.cancel() }
        .alert(intero.map { $0.stessaImmagine ? "\($0.voci.count) copie della stessa foto" : "\($0.voci.count) foto simili" } ?? "", isPresented: Binding(get: { intero != nil }, set: { if !$0 { intero = nil } }), presenting: intero) { g in
            Button(frase(g)) { tieniQuesta(g) }
            Button("Elimina tutte e \(g.voci.count)", role: .destructive) { Vibra.elimina(); withAnimation(fermo ? .quieta : .gesto) { mazzo.decidi(.elimina) } }
            Button("Annulla", role: .cancel) {}
        } message: { g in
            Text(g.stessaImmagine ? "Eliminandole tutte, di questa foto non ti resta niente." : "Eliminandole tutte, di questo momento non ti resta nessuna foto.")
        }
        .sheet(item: $info) { Informazioni(id: $0.id).environment(\.colorScheme, aspetto).tint(.blue).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $cestino, onDismiss: { mazzo.aggiorna() }) { Riepilogo().environment(\.colorScheme, aspetto).tint(.blue) }
        .sheet(item: $comprimi) { SchermataComprimi(ids: [$0.id]).environment(\.colorScheme, aspetto).tint(.blue).presentationBackground(Color(.systemBackground)) }
        .sheet(item: $condividi) { Condivisione(elementi: $0.elementi).presentationDetents([.medium, .large]) }
    }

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
            guard !Task.isCancelled, trascina == .zero, info == nil, comprimi == nil, !cestino, condividi == nil else { return }
            esegui(.tieni)
        }
    }

    // MARK: Testa

    private var testa: some View {
        HStack(spacing: 12) {
            Button { chiudi() } label: { Image(systemName: "chevron.down").frame(width: 24, height: 24) }
                .accessibilityLabel("Chiudi").accessibilityIdentifier("chiudi")
            Spacer(minLength: 0)
            Button { info = mostrata.map(Voluta.init) } label: {
                VStack(spacing: 1) {
                    HStack(spacing: 5) {
                        Text(mazzo.motivo ?? mostrata.flatMap { libreria.voce($0)?.data }?.giornoCompleto ?? mazzo.titolo).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "info.circle").font(.footnote).foregroundStyle(.white.opacity(0.7))
                    }
                    Text(conto).font(.caption).foregroundStyle(.white.opacity(0.7)).monospacedDigit().contentTransition(.numericText())
                }.contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Mostra le informazioni").accessibilityIdentifier("contatore")
            Spacer(minLength: 0)
            Button { cestino = true } label: {
                HStack(spacing: 5) {
                    Image(systemName: "trash")
                    if !libreria.cestino.isEmpty { Text(Formati.numero(libreria.cestino.count)).monospacedDigit().contentTransition(.numericText()) }
                }.font(.subheadline.weight(.semibold)).frame(minWidth: 24, minHeight: 24)
            }
            .disabled(libreria.cestino.isEmpty)
            .accessibilityLabel("Da eliminare: \(libreria.cestino.count)").accessibilityIdentifier("apri-cestino")
        }
        .buttonStyle(.glass).buttonBorderShape(.capsule).foregroundStyle(.white)
        .animation(.quieta, value: libreria.cestino.count)
    }

    private var conto: String {
        if let t = mazzo.traguardo { return "\(Formati.byte(mazzo.liberati)) di \(Formati.byte(t))" }
        return "\(Formati.numero(min(mazzo.decise + 1, mazzo.totale))) di \(Formati.numero(mazzo.totale))"
    }

    /// Quanto manca al traguardo: si riempie con quello che scegli di eliminare.
    private func traguardo(_ t: Int64) -> some View {
        Capsule().fill(.white.opacity(0.22)).frame(height: 5)
            .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Color.libera).frame(width: g.size.width * min(1, CGFloat(mazzo.liberati) / CGFloat(max(1, t)))) } }
            .animation(.quieta, value: mazzo.liberati).accessibilityHidden(true)
    }

    // MARK: Carte

    private var carte: some View {
        GeometryReader { g in
            ZStack {
                ForEach(mazzo.finestra, id: \.carta.id) { p, c in
                    CartaVista(carta: c, attiva: p == 0, scelta: p == 0 ? $scelta : .constant(nil), spinta: p == 0 ? trascina : .zero, soglia: soglia(g.size), zooma: $zooma)
                        // La prossima foto affiora solo mentre sposti questa: ferma, sullo schermo ce n'è una sola.
                        .scaleEffect(p > 0 ? 0.92 + 0.08 * scoperta(g.size) : 1)
                        .opacity(p > 1 ? 0 : p == 1 ? scoperta(g.size) : 1)
                        .rotationEffect(p == 0 ? inclinazione(trascina, g.size) : p < 0 ? inclinazione(uscita(c, g.size), g.size) : .zero)
                        .offset(p == 0 ? trascina : p < 0 ? uscita(c, g.size) : .zero)
                        .zIndex(Double(-p))
                        .allowsHitTesting(p == 0)
                        .accessibilityHidden(p != 0)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .contentShape(.rect)
            .gesture(gesto(g.size))
        }
        .padding(.horizontal, 16)
    }

    private func scoperta(_ s: CGSize) -> Double { Double(min(1, hypot(trascina.width, min(0, trascina.height)) / (s.width * 0.45))) }

    private func soglia(_ s: CGSize) -> CGFloat { s.width * 0.28 }

    private func inclinazione(_ t: CGSize, _ s: CGSize) -> Angle {
        fermo ? .zero : .degrees(Double(t.width / max(1, s.width)) * 11 * (presaInAlto ? 1 : -1))
    }

    private func uscita(_ c: Mazzo.Carta, _ s: CGSize) -> CGSize {
        switch mazzo.uscite[c.id] {
        case .sinistra: CGSize(width: -s.width * 1.55, height: 30)
        case .su: CGSize(width: 0, height: -s.height * 1.4)
        case .destra, nil: CGSize(width: s.width * 1.55, height: 30)
        }
    }

    private func gesto(_ s: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if zooma { annullato = true; oltre = nil }
                guard !annullato else { if trascina != .zero { withAnimation(.gesto) { trascina = .zero } }; return }
                if trascina == .zero { presaInAlto = v.startLocation.y < s.height * 0.6; attesa?.cancel() }
                trascina = v.translation
                let o = verso(v.translation, v.translation, s)
                if o != oltre { oltre = o; if o != nil { Vibra.soglia() } }
            }
            .onEnded { v in
                oltre = nil
                if annullato { annullato = false; withAnimation(.gesto) { trascina = .zero }; return }
                guard let o = verso(v.translation, v.predictedEndTranslation, s) else { withAnimation(.gesto) { trascina = .zero }; return }
                esegui(o == .sinistra ? .elimina : o == .destra ? .tieni : .dopo)
            }
    }

    /// Conta dove la foto andrebbe a finire, non solo dove è: basta un colpetto deciso.
    private func verso(_ t: CGSize, _ previsto: CGSize, _ s: CGSize) -> Mazzo.Verso? {
        if t.height < -60, abs(previsto.height) > abs(previsto.width) * 1.3, previsto.height < -s.height * 0.26 { return .su }
        // Sotto i 50 punti è un tocco incerto, anche se veloce: non decide mai.
        guard abs(t.width) > 50, t.width * previsto.width > 0, abs(previsto.width) > soglia(s) else { return nil }
        return previsto.width < 0 ? .sinistra : .destra
    }

    private func esegui(_ s: Scelta) {
        guard let c = mazzo.carta else { return }
        // Di un gruppo si crede facilmente che ne resti una: prima di segnarle tutte si chiede.
        if s == .elimina, case let .gruppo(g) = c { withAnimation(.gesto) { trascina = .zero }; intero = g; return }
        s == .elimina ? Vibra.elimina() : Vibra.tieni()
        withAnimation(fermo ? .quieta : .gesto) { mazzo.decidi(s); trascina = .zero }
    }

    private func tieniQuesta(_ g: Gruppo) {
        Vibra.elimina()
        withAnimation(fermo ? .quieta : .gesto) { mazzo.tieniSolo(scelta ?? g.migliore) }
    }

    /// Quante se ne vanno tenendo solo quella mostrata. Le preferite restano comunque.
    private func altre(_ g: Gruppo) -> Int { let q = scelta ?? g.migliore; return g.voci.filter { $0 != q && libreria.voce($0)?.preferita != true }.count }

    private func leAltre(_ n: Int) -> String { n == 1 ? "elimina l'altra" : "elimina le altre \(n)" }
    private func frase(_ g: Gruppo) -> String { let n = altre(g); return n == 0 ? "Tieni questa" : "Tieni questa, \(leAltre(n))" }

    // MARK: Comandi

    /// Ogni comando ha scritto sotto che cosa fa: in un gruppo il cestino vale per tutte, e si deve leggere prima di toccarlo.
    private var comandi: some View {
        let spinta = trascina.width / 110
        var gruppo: Gruppo? { if case let .gruppo(g)? = mazzo.carta { g } else { nil } }
        return GlassEffectContainer(spacing: 10) {
            HStack(alignment: .top, spacing: 0) {
                tondo("trash", gruppo == nil ? "Elimina" : "Elimina tutte", colore: .red, forza: max(0, -spinta)) { esegui(.elimina) }.accessibilityIdentifier("elimina")
                Spacer(minLength: 0)
                piccolo("arrow.uturn.backward", "Annulla") { Vibra.tieni(); withAnimation(fermo ? .quieta : .gesto) { mazzo.annulla() } }
                    .disabled(!mazzo.annullabile).opacity(mazzo.annullabile ? 1 : 0.45).accessibilityIdentifier("annulla")
                Spacer(minLength: 0)
                if let g = gruppo {
                    let n = altre(g)
                    Button { tieniQuesta(g) } label: {
                        VStack(spacing: 0) {
                            Text("Tieni questa").font(.subheadline.weight(.semibold))
                            if n > 0 { Text(leAltre(n)).font(.caption) }
                        }.lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 4).frame(height: 42)
                    }
                    .buttonStyle(.glassProminent).tint(.white).foregroundStyle(.black).frame(height: Self.lato)
                    .accessibilityLabel(frase(g)).accessibilityIdentifier("tieni-solo")
                } else {
                    piccolo("bookmark", "Dopo") { esegui(.dopo) }.accessibilityIdentifier("dopo")
                    Spacer(minLength: 0)
                    altro
                }
                Spacer(minLength: 0)
                tondo("checkmark", gruppo == nil ? "Tieni" : "Tieni tutte", colore: .green, forza: max(0, spinta)) { esegui(.tieni) }.accessibilityIdentifier("tieni")
            }
        }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private static let lato: CGFloat = 66

    private func nome(_ t: String) -> some View { Text(t).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).fixedSize() }

    private func tondo(_ simbolo: String, _ testo: String, colore: Color, forza: CGFloat, _ azione: @escaping () -> Void) -> some View {
        let f = Double(min(1, forza))
        return Button(action: azione) {
            VStack(spacing: 6) {
                Image(systemName: simbolo).font(.system(size: 25, weight: .semibold)).foregroundStyle(f > 0.5 ? .white : colore)
                    .frame(width: Self.lato, height: Self.lato).glassEffect(.regular.tint(colore.opacity(f * 0.95)).interactive(), in: .circle)
                    .scaleEffect(1 + f * 0.1)
                nome(testo)
            }.frame(width: 80).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(testo)
    }

    private func piccolo(_ simbolo: String, _ testo: String, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) {
            VStack(spacing: 6) {
                Image(systemName: simbolo).font(.system(size: 18, weight: .medium)).foregroundStyle(.white).frame(width: 50, height: 50)
                    .glassEffect(.regular.interactive(), in: .circle).frame(height: Self.lato)
                nome(testo)
            }.frame(width: 56).contentShape(.rect)
        }.buttonStyle(.plain).accessibilityLabel(testo)
    }

    /// Il vetro va sul menu e non sulla sua etichetta: dentro, iOS lo ridisegna più grande degli altri.
    private var altro: some View {
        VStack(spacing: 6) { menu.frame(height: Self.lato); nome("Altro").accessibilityHidden(true) }.frame(width: 56)
    }

    private var menu: some View {
        Menu {
            if let id = mostrata, let v = libreria.voce(id) {
                // Per un video che vuoi tenere: stesso ricordo, molto meno spazio.
                if v.video { Button("Comprimi", systemImage: "arrow.down.right.and.arrow.up.left") { comprimi = Voluta(id: id) } }
                Button("Condividi", systemImage: "square.and.arrow.up") { preparo = true; Task { condividi = await Condiviso.prepara(id, libreria); preparo = false } }
                Button("Informazioni", systemImage: "info.circle") { info = Voluta(id: id) }
            }
        } label: {
            ZStack { if preparo { ProgressView().tint(.white) } else { Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium)).foregroundStyle(.white) } }.frame(width: 50, height: 50).contentShape(.circle)
        }
        .disabled(preparo).buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Altro")
    }
}

/// Una foto da mostrare in un foglio.
struct Voluta: Identifiable, Hashable { let id: String }

/// I colori della foto, sfocati e scuri: la stanza prende la luce dell'immagine.
private struct Fondale: View {
    var id: String?
    var body: some View {
        ZStack {
            Color.black
            if let id {
                Foto(id: id, scala: 0.08).blur(radius: 50, opaque: true).opacity(0.42).id(id).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: id)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: Fine

private struct FineMazzo: View {
    var mazzo: Mazzo
    var aspetto: ColorScheme
    var prosegui: (Mazzo) -> Void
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
        case .vuoto: chiusura(mazzo.origine == .dopo ? "Niente in sospeso" : "Già tutto visto", mazzo.origine == .giorno ? "Domani ci saranno altri ricordi." : "Qui non restano foto da decidere.", foto: [])
        case .tenute: chiusura(titoloFine, testoTenute, foto: Array(mazzo.viste.filter { libreria.scelta($0) == .tieni }.suffix(3)))
        case .riepilogo:
            Riepilogo(sessione: mazzo.viste, titolo: mazzo.raggiunto ? "Traguardo raggiunto" : mazzo.titolo, indietro: { withAnimation(.gesto) { mazzo.annulla() } }, chiudi: chiudi)
                .environment(\.colorScheme, aspetto).tint(.blue)
        }
    }

    private func chiusura(_ t: String, _ s: String, foto: [String]) -> some View {
        VStack(spacing: 0) {
            HStack {
                if !mazzo.viste.isEmpty { Button("Annulla l'ultima", systemImage: "arrow.uturn.backward") { withAnimation(.gesto) { mazzo.annulla() } }.labelStyle(.simbolo) }
                Spacer()
            }.buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).frame(height: 50)
            Spacer()
            if !foto.isEmpty {
                HStack(spacing: 10) { ForEach(foto, id: \.self) { Foto(id: $0).frame(width: 104, height: 138).clipShape(.rect(cornerRadius: Misure.angoloMedio, style: .continuous)) } }.padding(.bottom, 30)
            }
            Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).symbolRenderingMode(.palette).foregroundStyle(.white, .green).accessibilityHidden(true)
            Text(t).largo(30, .heavy).padding(.top, 14)
            Text(s).font(.title3).foregroundStyle(.white.opacity(0.75)).padding(.top, 4)
            Spacer()
            VStack(spacing: 10) {
                if let f = seguente { PulsanteGrande("Continua con \(Formati.mese(f.mese.mese).minuscola)\(f.mese.anno == annoOra ? "" : " \(f.mese.anno)")") { prosegui(Mazzo(.mese(f.mese), libreria)) }.accessibilityIdentifier("fine-continua") }
                else if mazzo.origine == .caso { PulsanteGrande("Altre 30") { prosegui(Mazzo(.caso, libreria)) }.accessibilityIdentifier("fine-continua") }
                PulsanteSecondario("Chiudi", azione: chiudi).accessibilityIdentifier("fine-chiudi")
            }
        }
        .foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).padding(.horizontal, Misure.margine).padding(.vertical, 8)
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
