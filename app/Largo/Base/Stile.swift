import SwiftUI
import UIKit
import Nucleo

/// Tutta la grafica di Largo sta qui e in `Comune/Lettere.swift` (carattere e colori).
/// Tre livelli e basta: una parola grande per pagina, le righe tutte uguali fra loro, le scritte piccole. Quello che si tocca ha un fondo, una freccia o un segno: una scritta nuda non è mai un comando nascosto.

@MainActor enum Misure {
    static let margine: CGFloat = 16
    static let larghezza: CGFloat = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
    static let piena = larghezza - margine * 2
    /// Altezza delle maiuscole: la cifra o la parola che apre una pagina, il suo titolo, il nome di una riga, i comandi grandi, le schede.
    static let cifra: CGFloat = 54, titolo: CGFloat = 38, nome: CGFloat = 22, comando: CGFloat = 23, scheda: CGFloat = 19
    /// Il nome dell'app all'ingresso, che da stretto si allarga.
    static let eroe: CGFloat = 96, stretta = (piena * 0.427).rounded()
    /// Una riga con le sue foto quadrate, una riga senza foto, un tasto, la lastra in fondo, la testata, le schede.
    static let riga: CGFloat = 92, voce: CGFloat = 64, tasto: CGFloat = 46, lastra: CGFloat = 60, testata: CGFloat = 48, barra: CGFloat = 50
    /// Quanto posto lasciare in fondo a una pagina con le schede.
    static let sottoLeSchede = barra + lastra + 28
    /// Colonne di foto attaccate: larghezze a pixel interi, altrimenti fra una e l'altra si vede un filo di carta.
    static func colonne(_ n: Int) -> [CGFloat] {
        let k = UIScreen.main.scale, tutti = Int(larghezza * k), base = tutti / n
        return (0..<n).map { CGFloat(base + ($0 < tutti % n ? 1 : 0)) / k }
    }
}

extension Animation {
    /// Molla breve per i gesti, senza rimbalzi vistosi.
    static let gesto = Animation.spring(response: 0.34, dampingFraction: 0.88)
    /// Le lettere che si allargano e spingono: hanno un po' di peso.
    static let spinta = Animation.spring(response: 0.48, dampingFraction: 0.82)
    static let quieta = Animation.smooth(duration: 0.25)
}

/// Vibrazioni con un significato fisso: soglia superata, scelta fatta, operazione riuscita.
@MainActor enum Vibra {
    private static let leggera = UIImpactFeedbackGenerator(style: .light)
    private static let secca = UIImpactFeedbackGenerator(style: .rigid)
    private static let esito = UINotificationFeedbackGenerator()
    private static var attiva: Bool { Preferenze.condivise.vibrazione }
    static func prepara() { guard attiva else { return }; leggera.prepare(); secca.prepare() }
    static func soglia() { if attiva { leggera.impactOccurred(intensity: 0.6) } }
    static func tieni() { if attiva { leggera.impactOccurred() } }
    static func elimina() { if attiva { secca.impactOccurred(intensity: 0.8) } }
    static func riuscito() { if attiva { esito.notificationOccurred(.success) } }
    static func no() { if attiva { esito.notificationOccurred(.warning) } }
}

/// Chi tocca lo vede subito, e niente si sposta.
struct Premuta: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Una parola nelle lettere di Largo, sempre della stessa forma. Per VoiceOver c'è il testo di chi la usa.
struct Nome: View {
    var testo: String
    var alta: CGFloat
    /// Lo spazio che c'è: oltre, la parola si stringe, e se è un nome lungo va su due righe.
    var entro: CGFloat
    var colore = Color.inchiostro
    @MainActor init(_ testo: String, alta: CGFloat = Misure.nome, entro: CGFloat = Misure.piena, colore: Color = .inchiostro) { self.testo = testo; self.alta = alta; self.entro = entro; self.colore = colore }
    var body: some View {
        let righe = divise
        VStack(alignment: .leading, spacing: alta * 0.3) {
            ForEach(Array(righe.enumerated()), id: \.offset) { _, t in
                let m = Lettere.misura(t, alta: alta, entro: entro)
                Parola(t).fill(colore).frame(width: m.width, height: m.height)
            }
        }
        // La virgola scende sotto la riga: le si lascia il posto, così non tocca quello che viene dopo.
        .padding(.bottom, righe.last?.contains(",") == true ? alta * 0.14 : 0).accessibilityHidden(true)
    }
    private var divise: [String] {
        let t = Lettere.maiuscole(testo)
        guard Lettere.estremi(t).stretta * alta > entro else { return [t] }
        return Array(Lettere.spezza(testo, in: CGSize(width: entro, height: alta * 2.3)).prefix(2))
    }
}

/// Una riga che apre delle foto: il nome, che cosa c'è dentro, e due foto quadrate attaccate al bordo. Finita, le foto non ci sono più.
struct RigaFoto: View {
    var parola: String
    var sotto: String
    /// A che punto sei, se hai già cominciato.
    var quota: Double?
    var foto: [String] = []
    /// Da dove parte l'apertura del mazzo.
    var sorgente: (id: String, spazio: Namespace.ID)?
    /// Quello che dice VoiceOver, se la parola scritta è abbreviata.
    var nome: String?
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        let viste = Array(foto.prefix(2)), occupa = CGFloat(viste.count) * Misure.riga, libera = Misure.larghezza - occupa - Misure.margine - 14
        VStack(alignment: .leading, spacing: 9) {
            Nome(parola, entro: libera)
            Text(sotto).font(.subheadline.weight(.medium)).foregroundStyle(Color.inchiostro).lineLimit(corpo.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8).contentTransition(.numericText())
            if let quota { Avanzamento(quota: quota, alta: 4).frame(width: min(libera, 150)) }
        }
        .frame(width: libera, alignment: .leading).padding(.leading, Misure.margine).padding(.vertical, 10)
        .frame(width: Misure.larghezza, alignment: .leading).frame(minHeight: viste.isEmpty ? Misure.voce : Misure.riga)
        .background(alignment: .trailing) {
            let fila = HStack(spacing: 0) { ForEach(viste, id: \.self) { Foto(id: $0).frame(width: Misure.riga) } }
            if let sorgente { fila.matchedTransitionSource(id: sorgente.id, in: sorgente.spazio) { $0.clipShape(.rect(cornerRadius: 0)) } } else { fila }
        }
        .clipped().contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(nome ?? parola), \(sotto)").accessibilityAddTraits(.isButton)
    }
}

/// Una riga che porta altrove e non ha foto da mostrare: il suo segno, che cosa fa, la freccia.
struct RigaVoce: View {
    enum Segno { case simbolo(String), marchio(String) }
    var segno: Segno
    var titolo: String
    var sotto: String
    var body: some View {
        HStack(spacing: 16) {
            Group {
                switch segno {
                case let .simbolo(s): Image(systemName: s).font(.system(size: 22, weight: .medium))
                case let .marchio(m): Image(m).resizable().scaledToFit().frame(width: 30, height: 26)
                }
            }.frame(width: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) { Text(titolo).font(.body.weight(.semibold)); Text(sotto).font(.footnote.weight(.medium)) }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.55)
        }
        .foregroundStyle(Color.inchiostro).padding(.vertical, 10).frame(minHeight: Misure.voce).overlay(alignment: .top) { Filo() }.padding(.horizontal, Misure.margine).contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(titolo), \(sotto)").accessibilityAddTraits(.isButton)
    }
}

/// La linea sottile fra una voce e l'altra.
struct Filo: View { var body: some View { Rectangle().fill(Color.inchiostro.opacity(0.25)).frame(height: 1).accessibilityHidden(true) } }

/// L'unico segno per scegliere, uguale in tutta l'app: vuoto o con la spunta. Rosso vuol dire che quella cosa si elimina.
struct Segno: View {
    var si: Bool
    var rosso = true
    var suFoto = true
    var body: some View {
        ZStack {
            Rectangle().fill(si ? (rosso ? Color.via : .lastra) : suFoto ? Color.black.opacity(0.35) : .clear)
            Rectangle().strokeBorder(suFoto ? Color.white : si ? .clear : .inchiostro, lineWidth: 2)
            if si { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(rosso || suFoto ? .white : Color.sullaLastra) }
        }.frame(width: 26, height: 26).accessibilityHidden(true)
    }
}

/// Il comando principale: una lastra d'inchiostro a tutta larghezza, attaccata al fondo. Rossa solo quando elimina.
@MainActor struct Lastra: View {
    var testo: String
    var ruolo: ButtonRole?
    var lavora = false
    var secondaria = false
    var azione: () -> Void
    @Environment(\.isEnabled) private var attiva
    init(_ testo: String, ruolo: ButtonRole? = nil, lavora: Bool = false, secondaria: Bool = false, azione: @escaping () -> Void) {
        self.testo = testo; self.ruolo = ruolo; self.lavora = lavora; self.secondaria = secondaria; self.azione = azione
    }
    private var sopra: Color { ruolo == .destructive ? .white : secondaria ? .sullaLastraDue : .sullaLastra }
    var body: some View {
        Button(role: ruolo, action: azione) {
            ZStack {
                Insegna(testo).fill(sopra).frame(height: Misure.comando).padding(.horizontal, Misure.margine).opacity(lavora ? 0 : attiva ? 1 : 0.38)
                if lavora { ProgressView().tint(sopra) }
            }.frame(maxWidth: .infinity).frame(height: Misure.lastra).contentShape(.rect)
        }
        .buttonStyle(Premuta()).accessibilityLabel(testo).disabled(lavora)
        .background(ruolo == .destructive ? Color.via : secondaria ? .lastraDue : .lastra)
    }
}

/// Un comando dentro la pagina: ha sempre un fondo, così si vede che è un tasto. `piccolo` sta accanto a una scritta.
struct Tasto: View {
    var testo: String
    var simbolo: String?
    var piccolo = false
    var azione: () -> Void
    init(_ testo: String, simbolo: String? = nil, piccolo: Bool = false, azione: @escaping () -> Void) { self.testo = testo; self.simbolo = simbolo; self.piccolo = piccolo; self.azione = azione }
    var body: some View { Button(action: azione) { Scritta(testo: testo, simbolo: simbolo, piccolo: piccolo) }.buttonStyle(Premuta()) }

    /// Come appare, anche per i menu e i collegamenti che non sono pulsanti.
    struct Scritta: View {
        var testo: String
        var simbolo: String?
        var piccolo = false
        @Environment(\.isEnabled) private var attivo
        var body: some View {
            HStack(spacing: 7) {
                if let simbolo { Image(systemName: simbolo).font(.footnote.weight(.bold)) }
                if !testo.isEmpty { Text(testo).lineLimit(1).minimumScaleFactor(0.75) }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.sullaLastraDue.opacity(attivo ? 1 : 0.4)).padding(.horizontal, 12)
            .frame(maxWidth: piccolo ? nil : .infinity, minHeight: piccolo ? 34 : Misure.tasto).background(Color.lastraDue.opacity(attivo ? 1 : 0.5))
            .frame(minHeight: 44).contentShape(.rect)
        }
    }
}

/// Un comando della testata: una scritta, come nelle altre app dell'iPhone.
struct Comando: View {
    var testo: String
    var simbolo: String?
    var azione: () -> Void
    @Environment(\.isEnabled) private var attivo
    init(_ testo: String, simbolo: String? = nil, azione: @escaping () -> Void) { self.testo = testo; self.simbolo = simbolo; self.azione = azione }
    var body: some View {
        Button(action: azione) {
            HStack(spacing: 5) {
                if let simbolo { Image(systemName: simbolo).font(testo.isEmpty ? .title3.weight(.medium) : .subheadline.weight(.bold)) }
                if !testo.isEmpty { Text(testo).font(.subheadline.weight(.semibold)).lineLimit(1) }
            }.foregroundStyle(Color.inchiostro.opacity(attivo ? 1 : 0.4)).frame(minWidth: 44, minHeight: Misure.testata).contentShape(.rect)
        }.buttonStyle(Premuta())
    }
}
extension View {
    /// Le didascalie: stesso inchiostro, un po' più leggero.
    func didascalia() -> some View { font(.footnote.weight(.medium)).foregroundStyle(Color.inchiostro.opacity(0.75)) }
}

/// In cima a un mazzo, appena hai segnato qualcosa: quante sono, e si va a rivederle.
struct DaRivedere: View {
    var quante: Int
    var fine = "da eliminare"
    var azione: () -> Void
    var body: some View {
        if quante > 0 {
            Button(action: azione) {
                Text("\(Formati.numero(quante)) \(fine)").font(.subheadline.weight(.bold)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(minHeight: 36).background(Color.via).frame(minHeight: Misure.testata).contentShape(.rect)
            }.buttonStyle(Premuta()).accessibilityLabel("Rivedi, \(Formati.numero(quante)) \(fine)").accessibilityIdentifier("apri-cestino")
        }
    }
}

/// Che cosa hai appena tenuto, con il modo per tornare indietro.
struct RigaAnnulla: View {
    var testo: String
    var azione: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(testo).font(.subheadline.weight(.medium)).contentTransition(.numericText()).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Tasto("Annulla", simbolo: "arrow.uturn.backward", piccolo: true, azione: azione).accessibilityIdentifier("rimetti")
        }.lineLimit(1).foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).padding(.vertical, 4)
    }
}

/// Titolo di una sezione, con un eventuale comando a destra.
struct TitoloSezione<D: View>: View {
    var testo: String
    @ViewBuilder var destra: D
    init(_ testo: String, @ViewBuilder destra: () -> D = { EmptyView() }) { self.testo = testo; self.destra = destra() }
    var body: some View {
        HStack(alignment: .center) {
            Text(testo).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            destra
        }.foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).frame(minHeight: Misure.testata).padding(.top, 18).padding(.bottom, 2)
    }
}

/// Due parole sopra una foto: su inchiostro pieno, si leggono su qualunque immagine.
struct Targa: View {
    var testo: String
    init(_ testo: String) { self.testo = testo }
    var body: some View { Text(testo).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(Color.sullaLastra).padding(.horizontal, 7).padding(.vertical, 4).background(Color.lastra) }
}

/// Una linea d'inchiostro che dice a che punto è un lavoro.
struct Avanzamento: View {
    var quota: Double
    var alta: CGFloat = 6
    var body: some View {
        Rectangle().fill(Color.inchiostro.opacity(0.2)).frame(height: alta).overlay(alignment: .leading) { GeometryReader { g in Rectangle().fill(Color.inchiostro).frame(width: g.size.width * min(1, max(0, quota))) } }
            .animation(.quieta, value: quota).accessibilityElement().accessibilityLabel("Avanzamento").accessibilityValue("\(Int(quota * 100)) per cento")
    }
}

/// Quando non c'è niente da fare qui: una parola e che cosa vuol dire.
struct Libero<C: View>: View {
    var parola: String
    var testo: String
    @ViewBuilder var comandi: C
    init(_ parola: String, _ testo: String, @ViewBuilder comandi: () -> C = { EmptyView() }) { self.parola = parola; self.testo = testo; self.comandi = comandi() }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Nome(parola, alta: Misure.titolo).padding(.bottom, 4)
            Text(testo).font(.body.weight(.medium)).foregroundStyle(Color.inchiostro)
            comandi
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 16).accessibilityElement(children: .contain).accessibilityLabel("\(parola). \(testo)")
    }
}

/// Poche alternative scritte in fila: quella scelta sta sopra un tratto d'inchiostro, che scorre da una parola all'altra.
struct Scelte<V: Hashable>: View {
    var voci: [(V, String)]
    @Binding var scelta: V
    @Namespace private var spazio
    @Environment(\.isEnabled) private var attiva
    @Environment(\.accessibilityReduceMotion) private var fermo
    init(_ voci: [(V, String)], _ scelta: Binding<V>) { self.voci = voci; _scelta = scelta }
    var body: some View {
        HStack(spacing: 28) {
            ForEach(voci, id: \.0) { v in
                let questa = v.0 == scelta
                Button { withAnimation(fermo ? nil : .gesto) { scelta = v.0 } } label: {
                    Text(v.1).font(.subheadline.weight(questa ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.8).padding(.vertical, 7)
                        .overlay(alignment: .bottom) { if questa { Rectangle().fill(Color.inchiostro).frame(height: 4).matchedGeometryEffect(id: "tratto", in: spazio) } }
                        .frame(minWidth: 44, minHeight: Misure.testata, alignment: .leading).contentShape(.rect)
                }.accessibilityAddTraits(questa ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }.buttonStyle(.plain).foregroundStyle(Color.inchiostro.opacity(attiva ? 1 : 0.4))
    }
}

/// A che punto è un video: una linea e una tacca, la stessa del taglio. Trascinando la tacca si alza.
struct Cursore: View {
    var valore: Double
    var fino: Double
    /// Dice quando si comincia e si smette di trascinare.
    var preso: (Bool) -> Void
    var vai: (Double) -> Void
    @GestureState private var trascina = false
    @Environment(\.accessibilityReduceMotion) private var fermo
    private let tacca: CGFloat = 4
    var body: some View {
        GeometryReader { g in
            let w = max(1, g.size.width - tacca), x = w * CGFloat(min(1, max(0, valore / max(0.1, fino))))
            ZStack(alignment: .leading) {
                Rectangle().opacity(0.35).frame(height: 2)
                Rectangle().frame(width: x, height: 2)
                Rectangle().frame(width: tacca, height: trascina ? 30 : 18).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(.rect)
            .animation(fermo ? nil : .gesto, value: trascina)
            .highPriorityGesture(DragGesture(minimumDistance: 0).updating($trascina) { _, s, _ in s = true }.onChanged { v in vai(fino * Double(min(1, max(0, (v.location.x - tacca / 2) / w)))) })
        }
        .onChange(of: trascina) { _, si in preso(si) }
        .frame(height: 44).foregroundStyle(Color.sullaLastra)
        .accessibilityElement().accessibilityIdentifier("cursore").accessibilityLabel("Posizione").accessibilityValue(Formati.durata(valore))
        .accessibilityAdjustableAction { vai(min(fino, max(0, valore + fino * ($0 == .increment ? 0.1 : -0.1)))) }
    }
}

/// Un passo numerato di una spiegazione.
struct Passo: View {
    var numero: Int
    var testo: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) { Text("\(numero)").fontWeight(.bold).monospacedDigit().frame(width: 14, alignment: .leading); Text(testo).fontWeight(.medium) }
            .font(.body).foregroundStyle(Color.inchiostro).accessibilityElement(children: .combine)
    }
}

/// Sinistra, titolo, destra. Il titolo sta al centro della pagina; se un comando è lungo si sposta quanto basta per non toccarlo.
struct TrePosti: Layout {
    var aria: CGFloat = 16
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let m = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: proposal.replacingUnspecifiedDimensions(by: CGSize(width: m.reduce(0) { $0 + $1.width }, height: 0)).width, height: m.map(\.height).max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let destra = subviews[2].sizeThatFits(.unspecified).width, sinistra = min(subviews[0].sizeThatFits(.unspecified).width, max(0, b.width - destra - aria))
        subviews[0].place(at: CGPoint(x: b.minX, y: b.midY), anchor: .leading, proposal: ProposedViewSize(width: sinistra, height: b.height))
        subviews[2].place(at: CGPoint(x: b.maxX, y: b.midY), anchor: .trailing, proposal: ProposedViewSize(width: destra, height: b.height))
        let da = b.minX + sinistra + (sinistra > 0 ? aria : 0), a = b.maxX - destra - (destra > 0 ? aria : 0)
        let larga = min(subviews[1].sizeThatFits(.unspecified).width, max(0, a - da)), x = max(da, min(b.midX - larga / 2, a - larga))
        subviews[1].place(at: CGPoint(x: x, y: b.midY), anchor: .leading, proposal: ProposedViewSize(width: larga, height: b.height))
    }
}

// MARK: Pagine

/// I comandi in cima: parole, sulla stessa riga dappertutto.
struct Testata<D: View>: View {
    var indietro: String?
    var id = "indietro"
    var titolo: String?
    /// Il titolo occupa il suo posto anche quando non si vede: comparendo non sposta niente.
    var mostra = true
    /// Una scritta a sinistra, dove non c'è niente a cui tornare.
    var sinistra: String?
    /// Appena la pagina scorre una linea la separa dalla testata: altrimenti le scritte sembrano tagliate a metà.
    var linea = false
    var torna: () -> Void = {}
    @ViewBuilder var destra: D
    var body: some View {
        TrePosti {
            HStack { if let indietro { Comando(indietro, simbolo: indietro == "Chiudi" ? nil : "chevron.left", azione: torna).accessibilityIdentifier(id) } else if let sinistra { Text(sinistra).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8) } }
            HStack { if let titolo { Text(titolo).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).opacity(mostra ? 1 : 0).accessibilityHidden(!mostra).accessibilityAddTraits(.isHeader) } }
            HStack { destra }
        }
        .foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).frame(height: Misure.testata).background(Color.carta).overlay(alignment: .bottom) { Filo().opacity(linea ? 1 : 0) }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

extension View {
    /// Una pagina intera: carta sotto, comandi scritti in cima, niente barra di sistema. Il gesto dal bordo per tornare indietro resta.
    func pagina(_ titolo: String? = nil, dopo: Bool = false, indietro: String? = nil, id: String = "indietro", sinistra: String? = nil, torna: @escaping () -> Void = {}) -> some View { pagina(titolo, dopo: dopo, indietro: indietro, id: id, sinistra: sinistra, torna: torna) { EmptyView() } }
    /// Con `dopo` il titolo compare solo quando quello grande della pagina è scorso via: prima sarebbe scritto due volte.
    func pagina<D: View>(_ titolo: String? = nil, dopo: Bool = false, indietro: String? = nil, id: String = "indietro", sinistra: String? = nil, torna: @escaping () -> Void = {}, @ViewBuilder destra: () -> D) -> some View {
        modifier(Cornice(titolo: titolo, dopo: dopo, indietro: indietro, id: id, sinistra: sinistra, torna: torna, destra: destra()))
            .background(Color.carta.ignoresSafeArea()).background(TornaDalBordo())
            .foregroundStyle(Color.inchiostro).tint(.inchiostro)
            .toolbar(.hidden, for: .navigationBar)
    }
    /// Quello che sta attaccato al fondo: i comandi della pagina.
    func fondo<F: View>(@ViewBuilder _ f: () -> F) -> some View { safeAreaInset(edge: .bottom, spacing: 0) { VStack(spacing: 0) { f() }.frame(maxWidth: .infinity).background(Color.carta) } }
    /// Gli elenchi di sistema, stampati sulla carta.
    func elenco() -> some View { listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, Misure.testata) }
    func voceElenco() -> some View { listRowBackground(Color.clear).listRowSeparatorTint(Color.inchiostro.opacity(0.25)).listRowInsets(EdgeInsets(top: 10, leading: Misure.margine, bottom: 10, trailing: Misure.margine)) }
}

private struct Cornice<D: View>: ViewModifier {
    var titolo: String?
    var dopo: Bool
    var indietro: String?
    var id: String
    var sinistra: String?
    var torna: () -> Void
    var destra: D
    /// 0 ferma in cima, 1 appena scorsa, 2 il titolo grande non si vede più.
    @State private var scorsa = 0
    func body(content: Content) -> some View {
        // La sfumatura di sistema sotto la testata qui non serve: c'è già la linea.
        content.scrollEdgeEffectHidden(true, for: .all).onScrollGeometryChange(for: Int.self) { let y = $0.contentOffset.y + $0.contentInsets.top; return y > 60 ? 2 : y > 3 ? 1 : 0 } action: { _, x in withAnimation(.quieta) { scorsa = x } }
            .safeAreaInset(edge: .top, spacing: 0) { Testata(indietro: indietro, id: id, titolo: titolo, mostra: !dopo || scorsa == 2, sinistra: sinistra, linea: scorsa > 0, torna: torna, destra: { destra }) }
    }
}

/// Senza la barra di sistema iOS spegne il gesto dal bordo: qui si riaccende, solo quando c'è una pagina a cui tornare.
private struct TornaDalBordo: UIViewControllerRepresentable {
    final class Guardia: NSObject, UIGestureRecognizerDelegate {
        weak var pila: UINavigationController?
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { (pila?.viewControllers.count ?? 0) > 1 }
    }
    final class Spia: UIViewController {
        let guardia: Guardia
        init(_ g: Guardia) { guardia = g; super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { nil }
        override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); guardia.pila = navigationController; navigationController?.interactivePopGestureRecognizer?.delegate = guardia; navigationController?.interactivePopGestureRecognizer?.isEnabled = true }
    }
    func makeCoordinator() -> Guardia { Guardia() }
    func makeUIViewController(context: Context) -> Spia { Spia(context.coordinator) }
    func updateUIViewController(_ c: Spia, context: Context) {}
}

// MARK: Testi

extension String {
    /// Il numero non si stacca dalla sua unità quando la frase va a capo.
    var unito: String { replacingOccurrences(of: " ", with: "\u{A0}") }
    var minuscola: String { prefix(1).lowercased() + dropFirst() }
    var iniziale: String { prefix(1).uppercased() + dropFirst() }
}

extension Peso {
    static func testo(_ byte: Int64, esatto: Bool) -> String { (esatto ? "" : "circa ") + Formati.byte(byte) }
}

extension Voce {
    var testoPeso: String { Peso.testo(peso, esatto: byte != nil) }
}

extension Date {
    var giornoMese: String { formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "it_IT"))) }
    var giornoCompleto: String { formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "it_IT"))) }
    var giornoBreve: String { formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "it_IT"))) }
    var ora: String { formatted(.dateTime.hour().minute().locale(Locale(identifier: "it_IT"))) }
}
