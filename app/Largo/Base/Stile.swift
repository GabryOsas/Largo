import SwiftUI
import UIKit
import Nucleo

/// Tutta la grafica di Largo sta qui e in `Comune/Lettere.swift` (carattere e colori).
/// Un solo margine per tutto: parole, foto e tasti partono e finiscono sulla stessa riga. Tre livelli: una parola grande per pagina, le righe tutte uguali fra loro, le scritte piccole.
/// Quello che si tocca ha un fondo, una freccia o un segno: una scritta nuda non è mai un comando nascosto.

@MainActor enum Misure {
    static let margine: CGFloat = 16
    static let larghezza: CGFloat = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
    static let piena = larghezza - margine * 2
    /// Altezza delle maiuscole: la cifra o la parola che apre una pagina, il suo titolo, il nome di una riga, i comandi grandi, le schede.
    static let cifra: CGFloat = 46, titolo: CGFloat = 32, nome: CGFloat = 20, comando: CGFloat = 19, scheda: CGFloat = 16
    /// Il nome dell'app all'ingresso, che da stretto si allarga.
    static let eroe: CGFloat = 96, stretta = (piena * 0.427).rounded()
    /// Una riga e la sua foto, una riga senza foto, un tasto, la lastra in fondo, la testata, le schede.
    static let riga: CGFloat = 80, foto: CGFloat = 64, voce: CGFloat = 64, tasto: CGFloat = 44, lastra: CGFloat = 56, testata: CGFloat = 48, barra: CGFloat = 52
    /// Quanto stanno lontani due comandi vicini, e due foto di una griglia.
    static let varco: CGFloat = 8, filo: CGFloat = 4
    /// Gli angoli: una carta, una lastra, un tasto, una foto piccola.
    static let angoloCarta: CGFloat = 18, angolo: CGFloat = 14, angoloTasto: CGFloat = 12, angoloFoto: CGFloat = 10
    /// Quanto posto lasciare in fondo a una pagina con le schede.
    static let sottoLeSchede = barra + lastra + varco * 2 + 34
    /// Il lato di una foto in una griglia, a pixel interi.
    static func lato(_ n: Int) -> CGFloat { let k = UIScreen.main.scale; return ((piena - filo * CGFloat(n - 1)) / CGFloat(n) * k).rounded(.down) / k }
    static func griglia(_ n: Int) -> [GridItem] { Array(repeating: GridItem(.fixed(lato(n)), spacing: filo), count: n) }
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

extension DynamicTypeSize {
    /// Le lettere di Largo sono disegni: quando ingrandisci i caratteri crescono con le altre scritte, un po' meno perché partono già grandi.
    var ingrandisce: CGFloat {
        switch self { case .xxLarge: 1.08; case .xxxLarge: 1.16; case .accessibility1: 1.28; case .accessibility2: 1.4; case .accessibility3, .accessibility4, .accessibility5: 1.5; default: 1 }
    }
}

/// Una parola nelle lettere di Largo, sempre della stessa forma. Per VoiceOver c'è il testo di chi la usa.
struct Nome: View {
    var testo: String
    var alta: CGFloat
    /// Lo spazio che c'è: un nome più lungo va su due righe.
    var entro: CGFloat
    var colore = Color.inchiostro
    @Environment(\.dynamicTypeSize) private var corpo
    @MainActor init(_ testo: String, alta: CGFloat = Misure.nome, entro: CGFloat = Misure.piena, colore: Color = .inchiostro) { self.testo = testo; self.alta = alta; self.entro = entro; self.colore = colore }
    var body: some View {
        let h = alta * corpo.ingrandisce
        VStack(alignment: .leading, spacing: h * 0.3) {
            ForEach(Array(Lettere.righe(testo, alta: h, entro: entro).enumerated()), id: \.offset) { _, t in
                let m = Lettere.misura(t, alta: h, entro: entro)
                Parola(t).fill(colore).frame(width: m.width, height: m.height)
            }
        }.accessibilityHidden(true)
    }
}

/// In cima a ogni pagina, sempre nello stesso punto: la parola grande e una riga che dice che cosa c'è qui.
struct Titolo<D: View>: View {
    var parola: String
    var sotto: String?
    var alta: CGFloat
    var detto: String?
    @ViewBuilder var destra: D
    @Environment(\.dynamicTypeSize) private var corpo
    /// `detto` è quello che legge VoiceOver, se non basta la scritta.
    @MainActor init(_ parola: String, _ sotto: String? = nil, alta: CGFloat = Misure.titolo, detto: String? = nil, @ViewBuilder destra: () -> D = { EmptyView() }) { self.parola = parola; self.sotto = sotto; self.alta = alta; self.detto = detto; self.destra = destra() }
    var body: some View {
        let sola = D.self == EmptyView.self
        // Sotto una cifra serve più aria: la virgola scende.
        VStack(alignment: .leading, spacing: max(12, alta * 0.34 * corpo.ingrandisce)) {
            HStack(alignment: .center, spacing: 12) {
                // VoiceOver legge parola e spiegazione insieme; quello che sta a destra resta un comando a sé.
                Nome(parola, alta: alta, entro: sola ? Misure.piena : Misure.piena - 64)
                    .background { Color.clear.accessibilityElement().accessibilityLabel(detto ?? [parola, sotto].compactMap { $0 }.joined(separator: ". ")).accessibilityAddTraits([.isHeader, .isStaticText]) }
                if !sola { Spacer(minLength: 0); destra }
            }
            if let sotto { Text(sotto).font(.subheadline.weight(.medium)).foregroundStyle(Color.inchiostro).fixedSize(horizontal: false, vertical: true).contentTransition(.numericText()).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 8).padding(.bottom, 16)
    }
}

/// La freccia di una riga che porta altrove.
struct Freccia: View { var body: some View { Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(Color.inchiostro.opacity(0.55)).accessibilityHidden(true) } }

/// Una riga che apre delle foto: una di loro, il nome, che cosa c'è dentro, la freccia. Finita, al posto della foto c'è la spunta.
struct RigaFoto: View {
    var parola: String
    var sotto: String
    /// A che punto sei, se hai già cominciato.
    var quota: Double?
    var foto: String?
    /// Da dove parte l'apertura del mazzo.
    var sorgente: (id: String, spazio: Namespace.ID)?
    /// Quello che dice VoiceOver, se la parola scritta è abbreviata.
    var nome: String?
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        let libera = Misure.piena - Misure.foto - 14 * 2 - 12
        HStack(spacing: 14) {
            if let sorgente { quadro.matchedTransitionSource(id: sorgente.id, in: sorgente.spazio) { $0.clipShape(.rect(cornerRadius: Misure.angoloFoto)) } } else { quadro }
            VStack(alignment: .leading, spacing: 7) {
                Nome(parola, entro: libera)
                Text(sotto).font(.subheadline.weight(.medium)).foregroundStyle(Color.inchiostro).lineLimit(corpo.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8).contentTransition(.numericText())
                if let quota { Avanzamento(quota: quota, alta: 4).frame(maxWidth: 160) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Freccia()
        }
        .padding(.horizontal, Misure.margine).padding(.vertical, 8).frame(minHeight: Misure.riga).contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(nome ?? parola), \(sotto)").accessibilityAddTraits(.isButton)
    }

    private var quadro: some View {
        ZStack {
            Rectangle().fill(Color.vassoio)
            if let foto { Foto(id: foto) } else { Image(systemName: "checkmark").font(.title3.weight(.bold)).foregroundStyle(Color.inchiostro) }
        }.frame(width: Misure.foto, height: Misure.foto).clipShape(.rect(cornerRadius: Misure.angoloFoto))
    }
}

/// Una riga che porta altrove e non ha foto da mostrare: il suo segno sta dove nelle altre c'è la foto, così le scritte restano in colonna.
struct RigaVoce: View {
    enum Segno { case simbolo(String), marchio(String) }
    var segno: Segno
    var titolo: String
    var sotto: String
    var body: some View {
        HStack(spacing: 14) {
            Group {
                switch segno {
                case let .simbolo(s): Image(systemName: s).font(.system(size: 25, weight: .medium))
                case let .marchio(m): Image(m).resizable().scaledToFit().frame(width: 34, height: 30)
                }
            }.frame(width: Misure.foto).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { Text(titolo).font(.body.weight(.semibold)); Text(sotto).font(.subheadline) }.frame(maxWidth: .infinity, alignment: .leading)
            Freccia()
        }
        .foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).padding(.vertical, 8).frame(minHeight: Misure.voce).contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(titolo), \(sotto)").accessibilityAddTraits(.isButton)
    }
}

/// La linea sottile fra una voce e l'altra.
struct Filo: View { var body: some View { Rectangle().fill(Color.inchiostro.opacity(0.2)).frame(height: 1).accessibilityHidden(true) } }

/// L'unico segno per scegliere, uguale in tutta l'app: vuoto o con la spunta. Rosso vuol dire che quella cosa si elimina.
struct Segno: View {
    var si: Bool
    var rosso = true
    var suFoto = true
    var body: some View {
        let forma = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            // Un filo scuro intorno al bianco: su uno screenshot chiaro il quadrato vuoto sparirebbe.
            if suFoto { RoundedRectangle(cornerRadius: 9, style: .continuous).inset(by: -1).strokeBorder(Color.notte.opacity(0.5), lineWidth: 1.5) }
            forma.fill(si ? (rosso ? Color.via : suFoto ? .notte : .lastra) : suFoto ? Color.notte.opacity(0.2) : .clear)
            forma.strokeBorder(suFoto ? Color.white : si ? .clear : .inchiostro, lineWidth: 2)
            if si { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(rosso || suFoto ? .white : Color.sullaLastra) }
        }.frame(width: 26, height: 26).accessibilityHidden(true)
    }
}

/// Il comando principale di una pagina: la parola nelle lettere di Largo e, se serve, che cosa fa. Rosso solo quando elimina.
@MainActor struct Lastra: View {
    var testo: String
    var sotto: String?
    var ruolo: ButtonRole?
    var lavora = false
    var secondaria = false
    var azione: () -> Void
    @Environment(\.isEnabled) private var attiva
    init(_ testo: String, sotto: String? = nil, ruolo: ButtonRole? = nil, lavora: Bool = false, secondaria: Bool = false, azione: @escaping () -> Void) {
        self.testo = testo; self.sotto = sotto; self.ruolo = ruolo; self.lavora = lavora; self.secondaria = secondaria; self.azione = azione
    }
    private var spenta: Bool { !attiva && !lavora }
    private var sopra: Color { spenta ? .sullaLastraDue.opacity(0.5) : ruolo == .destructive ? .white : secondaria ? .sullaLastraDue : .sullaLastra }
    private var fondo: Color { spenta ? .lastraDue.opacity(0.55) : ruolo == .destructive ? .via : secondaria ? .lastraDue : .lastra }
    var body: some View {
        Button(role: ruolo, action: azione) {
            ZStack {
                Scritta(testo: testo, sotto: sotto, colore: sopra).opacity(lavora ? 0 : 1)
                if lavora { ProgressView().tint(sopra) }
            }.frame(maxWidth: .infinity).frame(height: Misure.lastra).background(fondo, in: .rect(cornerRadius: Misure.angolo)).contentShape(.rect(cornerRadius: Misure.angolo))
        }
        .buttonStyle(Premuta()).accessibilityLabel([testo, sotto].compactMap { $0 }.joined(separator: ", ")).disabled(lavora)
    }

    /// Una riga, o due quando sotto c'è scritto che cosa succede: insieme stanno al centro della lastra.
    struct Scritta: View {
        var testo: String
        var sotto: String?
        var colore: Color
        var spinta: CGFloat = 1
        var body: some View {
            VStack(spacing: 7) {
                Insegna(testo, spinta: spinta).fill(colore).frame(height: sotto == nil ? Misure.comando : 16)
                if let sotto { Text(sotto).font(.system(size: 13, weight: .semibold)).foregroundStyle(colore).lineLimit(1).minimumScaleFactor(0.75).contentTransition(.numericText()) }
            }.padding(.horizontal, 10)
        }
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
            HStack(spacing: 6) {
                if let simbolo { Image(systemName: simbolo).font(testo.isEmpty ? .body.weight(.bold) : .footnote.weight(.bold)) }
                if !testo.isEmpty { Text(testo).lineLimit(1).minimumScaleFactor(0.75) }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.sullaLastraDue.opacity(attivo ? 1 : 0.4)).padding(.horizontal, testo.isEmpty ? 8 : 12)
            .frame(maxWidth: piccolo ? nil : .infinity, minHeight: piccolo ? 34 : Misure.tasto).background(Color.lastraDue.opacity(attivo ? 1 : 0.5), in: .rect(cornerRadius: piccolo ? 10 : Misure.angoloTasto))
            // Accanto a una lastra resta il comando più piccolo dei due, anche con i caratteri grandi.
            .frame(minHeight: 44).contentShape(.rect).dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
                if let simbolo { Image(systemName: simbolo).font(testo.isEmpty ? .title3.weight(.medium) : .body.weight(.semibold)) }
                if !testo.isEmpty { Text(testo).font(.body.weight(.semibold)).lineLimit(1) }
            }.foregroundStyle(Color.inchiostro.opacity(attivo ? 1 : 0.4)).frame(minWidth: 44, minHeight: Misure.testata, alignment: testo.isEmpty ? .trailing : .center).contentShape(.rect)
        }.buttonStyle(Premuta())
    }
}
extension View {
    /// Le didascalie: stesso inchiostro, un po' più leggero.
    func didascalia() -> some View { font(.footnote.weight(.medium)).foregroundStyle(Color.inchiostro.opacity(0.8)) }
}

/// In cima a un mazzo, appena hai segnato qualcosa: quante sono, e si va a rivederle.
struct DaRivedere: View {
    var quante: Int
    var fine = "da eliminare"
    var azione: () -> Void
    var body: some View {
        if quante > 0 {
            Button(action: azione) {
                HStack(spacing: 4) { Text("\(Formati.numero(quante)) \(fine)").monospacedDigit().contentTransition(.numericText()).lineLimit(1); Image(systemName: "chevron.right").font(.caption2.weight(.heavy)) }
                    .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(minHeight: 36).background(Color.via, in: .rect(cornerRadius: 10)).frame(minHeight: Misure.testata).contentShape(.rect)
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
        }.lineLimit(1).foregroundStyle(Color.inchiostro)
    }
}

/// Titolo di una sezione, con una riga che la spiega e un eventuale comando a destra.
struct TitoloSezione<D: View>: View {
    var testo: String
    var sotto: String?
    @ViewBuilder var destra: D
    init(_ testo: String, _ sotto: String? = nil, @ViewBuilder destra: () -> D = { EmptyView() }) { self.testo = testo; self.sotto = sotto; self.destra = destra() }
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(testo).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                if let sotto { Text(sotto).font(.subheadline).fixedSize(horizontal: false, vertical: true).contentTransition(.numericText()) }
            }
            Spacer(minLength: 0)
            destra
        }.foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).frame(minHeight: 44).padding(.top, 20).padding(.bottom, 4)
    }
}

/// Due parole sopra una foto: chiare su scuro, si leggono su qualunque immagine.
struct Targa: View {
    var testo: String
    init(_ testo: String) { self.testo = testo }
    var body: some View { Text(testo).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(Color.alba).padding(.horizontal, 8).padding(.vertical, 5).background(Color.notte, in: .rect(cornerRadius: 7)).dynamicTypeSize(...DynamicTypeSize.xxLarge) }
}

/// Una linea d'inchiostro che dice a che punto è un lavoro.
struct Avanzamento: View {
    var quota: Double
    var alta: CGFloat = 6
    var body: some View {
        Rectangle().fill(Color.inchiostro.opacity(0.2)).frame(height: alta).overlay(alignment: .leading) { GeometryReader { g in Rectangle().fill(Color.inchiostro).frame(width: g.size.width * min(1, max(0, quota))) } }.clipShape(.capsule)
            .animation(.quieta, value: quota).accessibilityElement().accessibilityLabel("Avanzamento").accessibilityValue("\(Int(quota * 100)) per cento")
    }
}

/// Quando non c'è niente da fare qui: una parola e che cosa vuol dire, dove di solito c'è il titolo.
struct Libero: View {
    var parola: String
    var testo: String
    init(_ parola: String, _ testo: String) { self.parola = parola; self.testo = testo }
    var body: some View { Titolo(parola, testo) }
}

/// Poche alternative, tutte in vista: quella scelta è piena.
struct Scelte<V: Hashable>: View {
    var voci: [(V, String)]
    @Binding var scelta: V
    @Namespace private var spazio
    @Environment(\.isEnabled) private var attiva
    @Environment(\.accessibilityReduceMotion) private var fermo
    init(_ voci: [(V, String)], _ scelta: Binding<V>) { self.voci = voci; _scelta = scelta }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(voci, id: \.0) { v in
                let questa = v.0 == scelta
                Button { withAnimation(fermo ? nil : .gesto) { scelta = v.0 } } label: {
                    Text(v.1).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(questa ? Color.sullaLastra : .sullaLastraDue).padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 40).background { if questa { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.lastra).matchedGeometryEffect(id: "scelta", in: spazio) } }.contentShape(.rect)
                }.accessibilityAddTraits(questa ? .isSelected : [])
            }
        }.padding(3).background(Color.lastraDue, in: .rect(cornerRadius: Misure.angoloTasto)).buttonStyle(.plain).opacity(attiva ? 1 : 0.5)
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

/// I tre puntini in cima a una pagina: apre un menu con quello che si usa di rado.
struct SegnoMenu: View { var body: some View { Image(systemName: "ellipsis.circle").font(.title3.weight(.medium)).foregroundStyle(Color.inchiostro).frame(minWidth: 44, minHeight: Misure.testata, alignment: .trailing).contentShape(.rect) } }

/// L'unico passo che iOS lascia a te, uguale ovunque si finisca di eliminare: come avere subito lo spazio.
struct SvuotaRecenti: View {
    var byte: Int64
    @State private var disco = Disco.noto
    private static let passi = ["In Foto apri Raccolte", "Scorri in fondo a Eliminati di recente", "Tocca Seleziona, i tre puntini, Elimina tutto"]
    var body: some View {
        // Con pochi megabyte le due cifre sarebbero uguali: il confronto si mostra solo quando dice qualcosa.
        let ora = Formati.byte(disco.libero), poi = Formati.byte(disco.libero + byte)
        VStack(alignment: .leading, spacing: 14) {
            Text("Per avere subito lo spazio").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
            ForEach(Array(Self.passi.enumerated()), id: \.offset) { i, p in Passo(numero: i + 1, testo: p) }
            Text((disco.totale == 0 || ora == poi ? "" : "Adesso hai \(ora) liberi, dopo \(poi). ") + "Altrimenti iOS lo fa da solo fra 30 giorni.").didascalia()
        }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).padding(.top, 12)
            .task { disco = await Disco.aggiorna() }
    }
    /// I due comandi che stanno sotto: chiudere, oppure andare a svuotare.
    struct Comandi: View {
        var fine: () -> Void
        @Environment(\.openURL) private var apri
        var body: some View {
            HStack(spacing: Misure.varco) {
                Lastra("Fine", secondaria: true, azione: fine).accessibilityIdentifier("fatto-fine")
                Lastra("Apri Foto") { if let u = URL(string: "photos-redirect://") { apri(u) } }
            }
        }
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
            HStack { if let indietro { Comando(indietro, simbolo: indietro == "Chiudi" ? nil : "chevron.left", azione: torna).accessibilityIdentifier(id) } else if let sinistra { Text(sinistra).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8) } }
            HStack { if let titolo { Text(titolo).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).opacity(mostra ? 1 : 0).accessibilityHidden(!mostra).accessibilityAddTraits(.isHeader) } }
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
    /// Quello che resta fermo in fondo: i comandi della pagina, uno sotto l'altro, negli stessi margini di tutto il resto. Una linea li separa da quello che scorre dietro.
    func fondo<F: View>(@ViewBuilder _ f: () -> F) -> some View { safeAreaInset(edge: .bottom, spacing: 0) { Piede { f() } } }
    /// Gli elenchi di sistema, stampati sulla carta.
    func elenco() -> some View { listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, Misure.testata) }
    /// Titoli e testate dentro un elenco: hanno già il loro margine, scorrono con le righe e non si sovrappongono a niente.
    func voceTitolo() -> some View { listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden) }
    func voceElenco() -> some View { listRowBackground(Color.clear).listRowSeparatorTint(Color.inchiostro.opacity(0.25)).listRowInsets(EdgeInsets(top: 10, leading: Misure.margine, bottom: 10, trailing: Misure.margine)) }
}

/// I comandi fermi in fondo a una pagina.
struct Piede<F: View>: View {
    @ViewBuilder var dentro: F
    var body: some View {
        // Senza comandi non resta nemmeno la linea.
        Group(subviews: dentro) { v in
            if !v.isEmpty { VStack(spacing: Misure.varco) { v }.frame(maxWidth: .infinity).padding(.horizontal, Misure.margine).padding(.top, 12).padding(.bottom, 4).background(Color.carta).overlay(alignment: .top) { Filo() } }
        }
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
