import SwiftUI
import UIKit
import Nucleo

/// Tutta la grafica di Largo sta qui e in `Comune/Lettere.swift` (carattere e colori).
/// Tre regole. Una parola sola per pagina, che prende tutta la riga da un margine all'altro. Quello che si fa sta in fondo, in lastre che vanno da un bordo all'altro dello schermo e si toccano: rosso se elimina, inchiostro se no.
/// Tutto il resto è piccolo, in fila, con lo stesso margine e una linea sottile fra una riga e l'altra. Le lastre e i segni sono squadrati: niente tasti tondi.

@MainActor enum Misure {
    static let margine: CGFloat = 16
    static let larghezza: CGFloat = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
    static let piena = larghezza - margine * 2
    /// Altezza delle maiuscole: la parola che apre una pagina, quella sopra il mazzo, una lastra in fondo, una fascia dentro la pagina, le due schede.
    nonisolated static let titolo: CGFloat = 60, mazzo: CGFloat = 52, comando: CGFloat = 44, fascia: CGFloat = 34, scheda: CGFloat = 30
    /// Quanto è alta la zona della riga di casa: le lastre ci passano sotto e arrivano al bordo dello schermo.
    /// Si ricava dalla forma dello schermo e non si chiede alla finestra: chiederlo mentre SwiftUI disegna interrompeva l'aggiornamento, e una lastra poteva restare con il numero e il comando di prima.
    static let sotto: CGFloat = UIScreen.main.bounds.height / UIScreen.main.bounds.width > 2 ? 34 : 0
    /// La parte di una lastra che sta sopra quella zona. Dove la zona non c'è, serve posto per la riga piccola.
    static let lastra: CGFloat = 74 + max(0, 20 - sotto)
    static let barra: CGFloat = 50 + max(0, 10 - sotto)
    /// Una riga con la foto, la sua foto, una riga senza, un tasto dentro la pagina, la testata.
    nonisolated static let riga: CGFloat = 79, foto = CGSize(width: 52, height: 62), voce: CGFloat = 71, tasto: CGFloat = 34, testata: CGFloat = 44
    /// Quanto stanno lontane due foto vicine.
    static let filo: CGFloat = 4
    /// Gli angoli: una foto o un tasto, la carta del mazzo. Lastre, segni e targhe non ne hanno.
    static let angolo: CGFloat = 4, angoloCarta: CGFloat = 10
    /// Quanto posto lasciare in fondo a una pagina con le schede.
    static let sottoLeSchede: CGFloat = barra + fasciaCestino + 28
    static let fasciaCestino: CGFloat = 56
    /// Le foto di una griglia: larghe a pixel interi, alte un quinto in più.
    private static let k = UIScreen.main.scale
    static func lato(_ n: Int) -> CGFloat { ((piena - filo * CGFloat(n - 1)) / CGFloat(n) * k).rounded(.down) / k }
    static func alto(_ n: Int) -> CGFloat { n < 3 ? (lato(n) * 0.82).rounded() : (lato(n) * 1.2).rounded() }
    static func griglia(_ n: Int) -> [GridItem] { Array(repeating: GridItem(.fixed(lato(n)), spacing: filo), count: n) }
}

extension Animation {
    /// Molla breve per i gesti, senza rimbalzi vistosi.
    static let gesto = Animation.spring(response: 0.34, dampingFraction: 0.88)
    /// Le lettere che si allargano e spingono: hanno un po' di peso.
    static let spinta = Animation.spring(response: 0.44, dampingFraction: 0.85)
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

// MARK: Le parole grandi

/// Una parola che prende tutta la larghezza che le si dà. Per VoiceOver c'è il testo di chi la usa.
struct Piena: View {
    var testo: String
    var alta: CGFloat
    var entro: CGFloat
    var colore = Color.inchiostro
    /// Una cifra che cambia sotto gli occhi è sempre alta uguale, e il posto della virgola c'è anche quando la virgola non c'è: quello che sta sotto non si sposta.
    var cambia = false
    @MainActor init(_ testo: String, alta: CGFloat = Misure.titolo, entro: CGFloat? = nil, colore: Color = .inchiostro, cambia: Bool = false) { self.testo = testo; self.alta = alta; self.entro = entro ?? Misure.piena; self.colore = colore; self.cambia = cambia }
    /// Quanto è grande davvero: una parola cortissima si ferma dove finiscono le lettere più larghe.
    static func misura(_ testo: String, alta: CGFloat, entro: CGFloat) -> CGSize {
        let t = Lettere.maiuscole(testo), h = Lettere.altezza(t, entro: entro, alta: alta)
        return CGSize(width: min(entro, Lettere.estremi(t).larga * h * 1.06), height: h)
    }
    var body: some View {
        let m = cambia ? CGSize(width: min(entro, Lettere.estremi(Lettere.maiuscole(testo)).larga * alta * 1.06), height: alta) : Self.misura(testo, alta: alta, entro: entro)
        // La virgola scende sotto la riga.
        Parola(testo).fill(colore).frame(width: m.width, height: m.height).padding(.bottom, cambia || testo.contains(",") ? m.height * 0.12 : 0).accessibilityHidden(true)
    }
}

/// In cima a ogni pagina, sempre nello stesso punto: la parola grande e una riga che dice che cosa c'è qui.
struct Titolo: View {
    var parola: String
    var sotto: String?
    var alta: CGFloat
    var detto: String?
    var cambia: Bool
    /// `detto` è quello che legge VoiceOver, se non basta la scritta. `cambia` dove la parola è una cifra che si muove mentre la si guarda.
    @MainActor init(_ parola: String, _ sotto: String? = nil, alta: CGFloat = Misure.titolo, detto: String? = nil, cambia: Bool = false) { self.parola = parola; self.sotto = sotto; self.alta = alta; self.detto = detto; self.cambia = cambia }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // VoiceOver legge parola e spiegazione insieme.
            Piena(parola, alta: alta, cambia: cambia).background { Color.clear.accessibilityElement().accessibilityLabel(detto ?? [parola, sotto].compactMap { $0 }.joined(separator: ". ")).accessibilityAddTraits([.isHeader, .isStaticText]) }
            if let sotto { Text(sotto).font(.subheadline.weight(.semibold)).foregroundStyle(Color.inchiostro).fixedSize(horizontal: false, vertical: true).contentTransition(.numericText()).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 4).padding(.bottom, sotto == nil ? 10 : 14)
    }
}

/// Quando non c'è niente da fare qui: una parola e che cosa vuol dire, dove di solito c'è il titolo.
struct Libero: View {
    var parola: String
    var testo: String
    init(_ parola: String, _ testo: String) { self.parola = parola; self.testo = testo }
    var body: some View { Titolo(parola, testo) }
}

/// Titolo di una sezione, con una riga che la spiega e un eventuale comando a destra.
struct TitoloSezione<D: View>: View {
    var testo: String
    var sotto: String?
    @ViewBuilder var destra: D
    init(_ testo: String, _ sotto: String? = nil, @ViewBuilder destra: () -> D = { EmptyView() }) { self.testo = testo; self.sotto = sotto; self.destra = destra() }
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(testo).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                if let sotto { Text(sotto).didascalia().fixedSize(horizontal: false, vertical: true).contentTransition(.numericText()) }
            }.padding(.vertical, 9.5)
            Spacer(minLength: 0)
            destra
        }.foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).frame(minHeight: 44).padding(.top, 20).padding(.bottom, 2)
    }
}

// MARK: Le lastre

/// Un comando grande: la parola e, sotto, che cosa succede toccandolo. Rosso solo quando elimina.
struct Lastra {
    enum Tinta { case piena, rossa, chiara }
    var testo: String
    var sotto: String?
    var tinta: Tinta
    var id: String
    /// Quello che dice VoiceOver, se le due scritte non bastano.
    var detto: String?
    var lavora: Bool
    var spenta: Bool
    var azione: () -> Void
    init(_ testo: String, sotto: String? = nil, _ tinta: Tinta = .piena, id: String = "", detto: String? = nil, lavora: Bool = false, spenta: Bool = false, azione: @escaping () -> Void) {
        self.testo = testo; self.sotto = sotto; self.tinta = tinta; self.id = id; self.detto = detto; self.lavora = lavora; self.spenta = spenta; self.azione = azione
    }
    var fondo: Color { spenta ? .lastraDue : tinta == .rossa ? .via : tinta == .chiara ? .lastraDue : .lastra }
    /// Sul rosso le lettere sono della carta, qualunque sia il tema.
    var lettere: Color { spenta ? .sullaLastraDue.opacity(0.4) : tinta == .rossa ? .alba : tinta == .chiara ? .sullaLastraDue : .sullaLastra }
    var scritta: Color { spenta || tinta == .chiara ? .sullaLastraDue : tinta == .rossa ? .white : .sullaLastra }
}

/// I comandi di una pagina: una o due lastre una accanto all'altra, da un bordo all'altro e fino in fondo allo schermo. Le lettere hanno la stessa altezza e la stessa forma; il confine sta dove finisce la prima parola, e si sposta quando la parola cambia o quando il dito spinge.
struct Lastre: View {
    // Due campi e non un elenco: in un elenco di una voce sola la scritta nuova non arrivava sullo schermo.
    private let prima: Lastra?
    private let seconda: Lastra?
    /// Da -1, tutta la prima, a 1, tutta la seconda. 0 è il riposo.
    private let spinta: CGFloat
    @Environment(\.accessibilityReduceMotion) private var fermo
    init(_ voci: Lastra?..., spinta: CGFloat = 0) { let v = voci.compactMap { $0 }; prima = v.first; seconda = v.count > 1 ? v[1] : nil; self.spinta = spinta }

    var body: some View {
        let m = misure
        HStack(spacing: 0) {
            if let prima { PezzoDiLastra(voce: prima, larga: m.prima, alta: m.alta, scritta: scritta(spinta > 0)) }
            if let seconda { PezzoDiLastra(voce: seconda, larga: Misure.larghezza - m.prima, alta: m.alta, scritta: scritta(spinta < 0)).transition(.move(edge: .trailing)) }
        }
        .frame(width: Misure.larghezza, height: Misure.lastra, alignment: .topLeading)
        .animation(fermo ? nil : .spinta, value: [prima?.testo, seconda?.testo])
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// La riga piccola della lastra che si stringe sparisce prima di non starci più.
    private func scritta(_ stringe: Bool) -> Double { stringe && seconda != nil ? 1 - Double(min(1, abs(spinta) * 1.6)) : 1 }

    /// Quanto sono alte le lettere e dove finisce la prima lastra.
    private var misure: (alta: CGFloat, prima: CGFloat) {
        let voci = [prima, seconda].compactMap { $0 }, aria = Misure.margine * 2, libera = Misure.larghezza - aria * CGFloat(voci.count)
        let t = voci.map { Lettere.maiuscole($0.testo) }, strette = t.map { Lettere.estremi($0).stretta }
        let alta = min(Misure.comando, libera / max(0.01, strette.reduce(0, +)))
        guard voci.count == 2 else { return (alta, Misure.larghezza) }
        // Larghe in proporzione alle parole: così le lettere hanno la stessa forma nelle due lastre. La riga piccola deve comunque starci.
        let peso = t.map { Lettere.larga($0, 100) }, minimo = voci.indices.map { max(strette[$0] * alta, min(libera * 0.66, CGFloat(voci[$0].sotto?.count ?? 0) * 6.4)) }
        let riposo = min(max(libera * peso[0] / max(0.01, peso[0] + peso[1]), minimo[0]), max(minimo[0], libera - minimo[1])) + aria
        let meta = Misure.larghezza * (spinta < 0 ? 0.79 : 0.32)
        return (alta, riposo + (meta - riposo) * min(1, abs(spinta)))
    }
}

private struct PezzoDiLastra: View {
    var voce: Lastra
    var larga: CGFloat
    var alta: CGFloat
    var scritta: Double
    var body: some View {
        let l = voce, dentro = max(1, larga - Misure.margine * 2)
        Button(action: l.azione) {
            VStack(alignment: .leading, spacing: 8) {
                Parola(l.testo).fill(l.lettere).frame(width: dentro, height: alta).opacity(l.lavora ? 0.25 : 1)
                    .overlay { if l.lavora { ProgressView().tint(l.scritta).controlSize(.large) } }
                if let s = l.sotto { Text(s).font(.footnote.weight(.semibold)).foregroundStyle(l.scritta).lineLimit(1).minimumScaleFactor(0.75).contentTransition(.numericText()).frame(width: dentro, alignment: .leading).opacity(scritta) }
            }
            .padding(.horizontal, Misure.margine).padding(.top, 16)
            .frame(width: larga, height: Misure.lastra + Misure.sotto, alignment: .topLeading).background(l.fondo).clipped().contentShape(.rect)
        }
        .buttonStyle(Premuta()).disabled(l.spenta || l.lavora).accessibilityLabel(l.detto ?? [l.testo, l.sotto].compactMap { $0 }.joined(separator: ", ")).accessibilityIdentifier(l.id)
        // La lastra continua sotto la riga di casa, ma nella pagina conta solo la parte che le sta sopra.
        .frame(width: larga, height: Misure.lastra, alignment: .top)
    }
}

/// Una lastra in mezzo alla pagina, da un bordo all'altro: il comando che conta di più qui.
struct Banda: View {
    var testo: String
    var sotto: String?
    var detto: String?
    var azione: () -> Void
    init(_ testo: String, sotto: String? = nil, detto: String? = nil, azione: @escaping () -> Void) { self.testo = testo; self.sotto = sotto; self.detto = detto; self.azione = azione }
    var body: some View {
        Button(action: azione) {
            VStack(alignment: .leading, spacing: 9) {
                Parola(testo).fill(Color.sullaLastra).frame(width: Misure.piena, height: Misure.fascia)
                if let sotto { Text(sotto).font(.footnote.weight(.semibold)).foregroundStyle(Color.sullaLastra).lineLimit(1).minimumScaleFactor(0.75).contentTransition(.numericText()) }
            }.padding(.horizontal, Misure.margine).padding(.top, 16).padding(.bottom, sotto == nil ? 16 : 13).frame(maxWidth: .infinity, alignment: .leading).background(Color.lastra).contentShape(.rect)
        }.buttonStyle(Premuta()).accessibilityLabel(detto ?? [testo, sotto].compactMap { $0 }.joined(separator: ", ")).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: Le righe

/// La linea sottile fra una voce e l'altra.
struct Filo: View { var body: some View { Rectangle().fill(Color.inchiostro.opacity(0.22)).frame(height: 1).accessibilityHidden(true) } }

/// La freccia di una riga che porta altrove.
struct Freccia: View { var body: some View { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.inchiostro.opacity(0.55)).accessibilityHidden(true) } }

/// Lo scheletro di tutte le righe: qualcosa da vedere a sinistra, il nome e che cosa c'è dentro, una cifra a destra, e in fondo la freccia o il segno.
struct RigaBase<A: View, Z: View>: View {
    var titolo: String
    var sotto: String?
    var valore: String?
    var alta: CGFloat
    @ViewBuilder var prima: A
    @ViewBuilder var dopo: Z
    @Environment(\.dynamicTypeSize) private var corpo
    @MainActor init(_ titolo: String, _ sotto: String? = nil, valore: String? = nil, alta: CGFloat = Misure.voce, @ViewBuilder prima: () -> A = { EmptyView() }, @ViewBuilder dopo: @MainActor () -> Z = { Freccia() }) { self.titolo = titolo; self.sotto = sotto; self.valore = valore; self.alta = alta; self.prima = prima(); self.dopo = dopo() }
    var body: some View {
        // Con i caratteri molto grandi la cifra scende sotto, altrimenti schiaccia il nome.
        let grande = corpo.isAccessibilitySize
        HStack(spacing: 14) {
            prima
            VStack(alignment: .leading, spacing: 3) {
                Text(titolo).font(.body.weight(.bold)).lineLimit(grande ? 3 : 2).multilineTextAlignment(.leading)
                if let s = grande ? [sotto, valore].compactMap({ $0 }).joined(separator: ", ") : sotto, !s.isEmpty { Text(s).font(.subheadline).foregroundStyle(Color.inchiostro.opacity(0.78)).lineLimit(grande ? 4 : 2).multilineTextAlignment(.leading).contentTransition(.numericText()) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let valore, !grande { Text(valore).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).fixedSize().contentTransition(.numericText()) }
            dopo
        }
        .foregroundStyle(Color.inchiostro).padding(.vertical, 8).frame(minHeight: alta).overlay(alignment: .bottom) { Filo() }.padding(.horizontal, Misure.margine).contentShape(.rect)
    }
}

/// Una riga che apre delle foto. Finita, al posto della foto c'è la spunta.
struct RigaFoto: View {
    var parola: String
    var sotto: String
    var valore: String?
    var foto: String?
    /// Da dove parte l'apertura del mazzo.
    var sorgente: (id: String, spazio: Namespace.ID)?
    /// Quello che dice VoiceOver, se la parola scritta è abbreviata.
    var nome: String?

    var body: some View {
        RigaBase(parola, sotto, valore: valore, alta: Misure.riga, prima: {
            if let sorgente { quadro.matchedTransitionSource(id: sorgente.id, in: sorgente.spazio) { $0.clipShape(.rect(cornerRadius: Misure.angolo)) } } else { quadro }
        }).accessibilityElement(children: .ignore).accessibilityLabel([nome ?? parola, valore, sotto].compactMap { $0 }.joined(separator: ", ")).accessibilityAddTraits(.isButton)
    }

    private var quadro: some View {
        ZStack {
            Rectangle().fill(Color.lastraDue)
            if let foto { Foto(id: foto) } else { Spunta(quota: 1).stroke(Color.inchiostro, lineWidth: 3).frame(width: 26, height: 26) }
        }.frame(width: Misure.foto.width, height: Misure.foto.height).clipShape(.rect(cornerRadius: Misure.angolo))
    }
}

/// Una riga che porta altrove e non ha foto da mostrare: il suo segno sta dove nelle altre c'è la foto, così le scritte restano in colonna.
struct RigaVoce: View {
    enum Segno { case simbolo(String), marchio(String) }
    var segno: Segno
    var titolo: String
    var sotto: String
    var body: some View {
        RigaBase(titolo, sotto, prima: {
            Group {
                switch segno {
                case let .simbolo(s): Image(systemName: s).font(.system(size: 24, weight: .semibold))
                case let .marchio(m): Image(m).resizable().scaledToFit().frame(width: 34, height: 28)
                }
            }.frame(width: Misure.foto.width).accessibilityHidden(true)
        }).accessibilityElement(children: .ignore).accessibilityLabel("\(titolo), \(sotto)").accessibilityAddTraits(.isButton)
    }
}

/// Una riga da scegliere, per mail, file e copie: il segno, che cos'è, quanto pesa. Il tocco sceglie; se c'è qualcosa da guardare, la parola sotto la cifra lo apre.
struct RigaDaScegliere: View {
    var titolo: String
    var sotto: String
    var peso: String
    var scelta: Bool
    var id: String
    var apri: (() -> Void)?
    var azione: () -> Void
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        HStack(spacing: 0) {
            Button(action: azione) {
                HStack(spacing: 14) {
                    Segno(si: scelta, suFoto: false)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(titolo).font(.body.weight(.bold)).lineLimit(2)
                        Text(sotto).font(.subheadline).foregroundStyle(Color.inchiostro.opacity(0.78)).lineLimit(corpo.isAccessibilitySize ? 4 : 2)
                    }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    if apri == nil { cifra }
                }.frame(maxHeight: .infinity).contentShape(.rect)
            }.accessibilityLabel("\(titolo), \(sotto), \(peso)").accessibilityValue(scelta ? "Da eliminare" : "Non selezionato").accessibilityIdentifier("scegli-\(id)")
            if let apri {
                Button(action: apri) {
                    VStack(alignment: .trailing, spacing: 3) { cifra; Text("Guarda").font(.subheadline.weight(.semibold)).underline() }.frame(minWidth: 64, minHeight: 44, maxHeight: .infinity, alignment: .trailing).padding(.leading, 8).contentShape(.rect)
                }.accessibilityLabel("Guarda \(titolo)").accessibilityIdentifier("guarda-\(id)")
            }
        }
        .buttonStyle(.plain).foregroundStyle(Color.inchiostro).padding(.vertical, 8).frame(minHeight: Misure.voce).fixedSize(horizontal: false, vertical: true).overlay(alignment: .bottom) { Filo() }.padding(.horizontal, Misure.margine)
    }
    private var cifra: some View { Text(peso).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).fixedSize() }
}

/// Un passo numerato di una spiegazione.
struct Passo: View {
    var numero: Int
    var testo: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) { Text("\(numero)").fontWeight(.heavy).monospacedDigit().frame(width: 14, alignment: .leading); Text(testo).fontWeight(.medium); Spacer(minLength: 0) }
            .font(.body).foregroundStyle(Color.inchiostro).padding(.vertical, 12).overlay(alignment: .bottom) { Filo() }.accessibilityElement(children: .combine)
    }
}

// MARK: Scegliere

/// La spunta: si disegna mentre scegli.
struct Spunta: Shape {
    var quota: CGFloat
    var animatableData: CGFloat { get { quota } set { quota = newValue } }
    nonisolated func path(in r: CGRect) -> Path {
        let k = r.width / 34
        return Path { p in p.move(to: CGPoint(x: r.minX + 8 * k, y: r.minY + 17.5 * k)); p.addLine(to: CGPoint(x: r.minX + 14.5 * k, y: r.minY + 24 * k)); p.addLine(to: CGPoint(x: r.minX + 26.5 * k, y: r.minY + 11 * k)) }.trimmedPath(from: 0, to: quota)
    }
}

/// L'unico segno per scegliere, uguale in tutta l'app: un quadrato vuoto o con la spunta; su una foto c'è solo quando è scelta. Rosso vuol dire che quella cosa si elimina.
struct Segno: View {
    var si: Bool
    var rosso = true
    var suFoto = true
    var lato: CGFloat = 24
    @Environment(\.accessibilityReduceMotion) private var fermo
    var body: some View {
        let bordo = suFoto ? Color.notte : .inchiostro
        ZStack {
            Rectangle().fill(si ? (rosso ? Color.via : bordo) : .clear)
            if !si, !suFoto { Rectangle().strokeBorder(bordo, lineWidth: 2) }
            Spunta(quota: si ? 1 : 0).stroke(rosso ? .white : suFoto ? Color.alba : .carta, lineWidth: lato * 0.125)
        }.frame(width: lato, height: lato).animation(fermo ? nil : .spring(response: 0.3, dampingFraction: 0.75), value: si).accessibilityHidden(true)
    }
}

/// Acceso o spento, con lo stesso segno di tutto il resto.
struct Quadrato: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { Vibra.tieni(); c.isOn.toggle() } label: { HStack(spacing: 12) { c.label; Spacer(minLength: 0); Segno(si: c.isOn, rosso: false, suFoto: false) }.frame(minHeight: 32).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label }.toggleStyle(.switch) }
    }
}

/// Poche alternative, tutte in vista, da un bordo all'altro: quella scelta è piena.
struct Scelte<V: Hashable>: View {
    var voci: [(V, String)]
    @Binding var scelta: V
    @Environment(\.isEnabled) private var attiva
    @Environment(\.accessibilityReduceMotion) private var fermo
    init(_ voci: [(V, String)], _ scelta: Binding<V>) { self.voci = voci; _scelta = scelta }
    var body: some View {
        let dove = CGFloat(voci.firstIndex { $0.0 == scelta } ?? 0), larga = Misure.larghezza / CGFloat(max(1, voci.count))
        HStack(spacing: 0) {
            ForEach(voci, id: \.0) { v in
                let questa = v.0 == scelta
                Button { scelta = v.0 } label: {
                    Text(v.1).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(questa ? Color.sullaLastra : .sullaLastraDue).padding(.horizontal, 6).frame(width: larga, height: 48).contentShape(.rect)
                }.accessibilityAddTraits(questa ? .isSelected : [])
            }
        }
        .background(alignment: .leading) { Rectangle().fill(Color.lastra).frame(width: larga).offset(x: larga * dove) }
        .background(Color.lastraDue).animation(fermo ? nil : .spinta, value: scelta).buttonStyle(.plain).opacity(attiva ? 1 : 0.5).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

// MARK: I comandi piccoli

/// Un comando dentro la pagina: ha sempre un fondo, così si vede che è un tasto.
struct Tasto: View {
    var testo: String
    var simbolo: String?
    var azione: () -> Void
    init(_ testo: String, simbolo: String? = nil, azione: @escaping () -> Void) { self.testo = testo; self.simbolo = simbolo; self.azione = azione }
    var body: some View { Button(action: azione) { Scritta(testo: testo, simbolo: simbolo) }.buttonStyle(Premuta()) }

    /// Come appare, anche per i menu e i collegamenti che non sono pulsanti.
    struct Scritta: View {
        var testo: String
        var simbolo: String?
        @Environment(\.isEnabled) private var attivo
        var body: some View {
            HStack(spacing: 6) {
                if let simbolo { Image(systemName: simbolo).font(.footnote.weight(.bold)) }
                if !testo.isEmpty { Text(testo).lineLimit(1) }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.sullaLastraDue.opacity(attivo ? 1 : 0.4)).padding(.horizontal, 12)
            .frame(minHeight: Misure.tasto).background(Color.lastraDue.opacity(attivo ? 1 : 0.5), in: .rect(cornerRadius: Misure.angolo))
            .frame(minHeight: 44).contentShape(.rect).fixedSize(horizontal: true, vertical: false).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }
}

/// Un comando della testata: una scritta, come nelle altre app dell'iPhone.
struct Comando: View {
    var testo: String
    var simbolo: String?
    var azione: () -> Void
    init(_ testo: String, simbolo: String? = nil, azione: @escaping () -> Void) { self.testo = testo; self.simbolo = simbolo; self.azione = azione }
    var body: some View { Button(action: azione) { Scritta(testo: testo, simbolo: simbolo) }.buttonStyle(Premuta()) }

    struct Scritta: View {
        var testo: String
        var simbolo: String?
        @Environment(\.isEnabled) private var attivo
        @Environment(\.lato) private var lato
        var body: some View {
            HStack(spacing: 6) {
                if let simbolo { Image(systemName: simbolo).font(.subheadline.weight(.bold)) }
                Text(testo).font(.subheadline.weight(.semibold)).lineLimit(1).monospacedDigit().contentTransition(.numericText())
            }.foregroundStyle(Color.inchiostro.opacity(attivo ? 1 : 0.4)).frame(minWidth: 44, minHeight: Misure.testata, alignment: lato).contentShape(.rect)
        }
    }
}

/// I comandi che non sono né tenere né eliminare: in fila, larghi uguali, divisi da una linea.
struct Fila<F: View>: View {
    @ViewBuilder var dentro: F
    var body: some View {
        Group(subviews: dentro) { v in
            HStack(spacing: 0) {
                ForEach(Array(v.enumerated()), id: \.offset) { i, x in
                    if i > 0 { Rectangle().fill(Color.inchiostro.opacity(0.22)).frame(width: 1, height: 20).accessibilityHidden(true) }
                    x.frame(maxWidth: .infinity)
                }
            }
        }.frame(height: 48).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
struct VoceFila: View {
    var testo: String
    var simbolo: String?
    /// Il dito sta spingendo proprio verso questa scelta.
    var accesa = false
    @Environment(\.isEnabled) private var attivo
    var body: some View {
        HStack(spacing: 7) { if let simbolo { Image(systemName: simbolo).font(.footnote.weight(.bold)) }; Text(testo).lineLimit(1).minimumScaleFactor(0.8) }
            .font(.subheadline.weight(.semibold)).foregroundStyle(accesa ? Color.sullaLastra : .inchiostro.opacity(attivo ? 1 : 0.35)).frame(maxWidth: .infinity, maxHeight: .infinity).background(accesa ? Color.lastra : .clear).contentShape(.rect)
    }
}

extension View {
    /// Le didascalie: stesso inchiostro, un po' più leggero.
    func didascalia() -> some View { font(.subheadline).foregroundStyle(Color.inchiostro.opacity(0.78)) }
}

/// In cima a un mazzo, appena hai segnato qualcosa: quante sono, e si va a rivederle.
struct DaRivedere: View {
    var quante: Int
    var fine = "da eliminare"
    var azione: () -> Void
    var body: some View {
        if quante > 0 { Comando("Rivedi \(Formati.numero(quante))", azione: azione).accessibilityLabel("Rivedi, \(Formati.numero(quante)) \(fine)").accessibilityIdentifier("apri-cestino") }
    }
}

/// Che cosa hai appena tenuto, con il modo per tornare indietro.
struct RigaAnnulla: View {
    var testo: String
    var azione: () -> Void
    var body: some View {
        Striscia { Text(testo).font(.subheadline.weight(.semibold)).contentTransition(.numericText()).lineLimit(2); Spacer(minLength: 0); Tasto("Annulla", azione: azione).accessibilityIdentifier("rimetti") }
    }
}

/// Una riga ferma sopra le lastre: quello che serve sapere prima di toccarle.
struct Striscia<F: View>: View {
    @ViewBuilder var dentro: F
    var body: some View { HStack(spacing: 12) { dentro }.foregroundStyle(Color.inchiostro).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).padding(.horizontal, Misure.margine).overlay(alignment: .top) { Filo() }.dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
}

/// Due parole sopra una foto: chiare su scuro, si leggono su qualunque immagine.
struct Targa: View {
    var testo: String
    init(_ testo: String) { self.testo = testo }
    var body: some View { Text(testo).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(Color.alba).padding(.horizontal, 7).frame(minHeight: 24).background(Color.notte).dynamicTypeSize(...DynamicTypeSize.xxLarge) }
}

/// Una linea d'inchiostro che dice a che punto è un lavoro.
struct Avanzamento: View {
    var quota: Double
    var alta: CGFloat = 6
    var body: some View {
        Rectangle().fill(Color.lastraDue).frame(height: alta).overlay(alignment: .leading) { GeometryReader { g in Rectangle().fill(Color.inchiostro).frame(width: g.size.width * min(1, max(0, quota))) } }
            .animation(.quieta, value: quota).accessibilityElement().accessibilityLabel("Avanzamento").accessibilityValue("\(Int(quota * 100)) per cento")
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
        .frame(height: 44).foregroundStyle(Color.alba)
        .accessibilityElement().accessibilityIdentifier("cursore").accessibilityLabel("Posizione").accessibilityValue(Formati.durata(valore))
        .accessibilityAdjustableAction { vai(min(fino, max(0, valore + fino * ($0 == .increment ? 0.1 : -0.1)))) }
    }
}

/// L'unico passo che iOS lascia a te, uguale ovunque si finisca di eliminare: come avere subito lo spazio.
struct SvuotaRecenti: View {
    var byte: Int64
    @State private var disco = Disco.noto
    private static let passi = ["In Foto apri Raccolte", "Scorri in fondo a Eliminati di recente", "Tocca Seleziona, i tre puntini, Elimina tutto"]
    var body: some View {
        // Con pochi megabyte le due cifre sarebbero uguali: il confronto si mostra solo quando dice qualcosa.
        let ora = Formati.byte(disco.libero), poi = Formati.byte(disco.libero + byte)
        VStack(alignment: .leading, spacing: 0) {
            Text("Per avere subito lo spazio").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader).padding(.bottom, 4)
            ForEach(Array(Self.passi.enumerated()), id: \.offset) { i, p in Passo(numero: i + 1, testo: p) }
            Text((disco.totale == 0 || ora == poi ? "" : "Adesso hai \(ora) liberi, dopo \(poi). ") + "Altrimenti iOS lo fa da solo fra 30 giorni.").didascalia().fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).padding(.top, 16)
            .task { disco = await Disco.aggiorna() }
    }
    /// I due comandi che stanno sotto: chiudere, oppure andare a svuotare.
    struct Comandi: View {
        var fine: () -> Void
        @Environment(\.openURL) private var apri
        var body: some View { Lastre(Lastra("Fine", .chiara, id: "fatto-fine", azione: fine), Lastra("Apri Foto") { if let u = URL(string: "photos-redirect://") { apri(u) } }) }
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
            HStack { destra }.environment(\.lato, .trailing)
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
    /// Quello che resta fermo in fondo: le lastre della pagina, da un bordo all'altro, e quello che serve sapere prima di toccarle.
    func fondo<F: View>(@ViewBuilder _ f: () -> F) -> some View { safeAreaInset(edge: .bottom, spacing: 0) { Piede { f() } } }
    /// Gli elenchi di sistema, stampati sulla carta.
    func elenco() -> some View { listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 1).environment(\.defaultMinListHeaderHeight, 0) }
    /// Titoli e testate dentro un elenco: hanno già il loro margine, scorrono con le righe e non si sovrappongono a niente.
    func voceTitolo() -> some View { listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden) }
    /// Una riga qualunque di un elenco: stessa altezza minima, stesso margine, la linea sotto.
    func voceElenco(_ filo: Bool = true) -> some View { padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).overlay(alignment: .bottom) { if filo { Filo() } }.padding(.horizontal, Misure.margine).voceTitolo() }
}

/// Quello che sta fermo in fondo a una pagina: una riga sull'altra, senza spazi in mezzo.
/// Se è vuoto non copre niente, e la lista arriva fino al bordo dello schermo.
struct Piede<F: View>: View {
    @ViewBuilder var dentro: F
    var body: some View {
        VStack(spacing: 0) { dentro }.frame(maxWidth: .infinity)
            .background { GeometryReader { g in if g.size.height > 0 { Color.carta.ignoresSafeArea(edges: .bottom) } } }
    }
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
