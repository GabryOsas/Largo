import SwiftUI
import UIKit
import Nucleo

/// Tutta la grafica di Largo sta qui e in `Comune/Lettere.swift` (carattere e colori). Una regola sola: la parola si allarga quanto lo spazio liberato e spinge fuori le foto.
/// Niente angoli tondi, ombre, icone o riquadri: righe attaccate una all'altra, parole e fotografie.

@MainActor enum Misure {
    static let margine: CGFloat = 16
    static let larghezza: CGFloat = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
    /// Altezza delle lettere nelle righe, nella riga grande in cima, sulle lastre e nella barra in fondo.
    static let lettere: CGFloat = 44, lettereGrandi: CGFloat = 96, lettereLastra: CGFloat = 28, lettereBarra: CGFloat = 24
    nonisolated static let lastra: CGFloat = 76
    static let riga: CGFloat = 100, rigaGrande: CGFloat = 168, barra: CGFloat = 56, testata: CGFloat = 48
    /// La parola da ferma è stretta fra il margine e le foto; piena, occupa tutta la riga.
    static let piena = larghezza - margine * 2
    static let stretta = (piena * 0.427).rounded()
    static func parola(_ quota: Double) -> CGFloat { stretta + (piena - stretta) * CGFloat(min(1, max(0, quota))) }
    /// Dove cominciano le foto quando la parola è stretta, e quanto spazio hanno.
    static let foto = larghezza - stretta - margine * 2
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

/// Una parola in lettere di Largo, larga e alta quanto si vuole. Per VoiceOver c'è il testo di chi la usa.
struct Scritta: View {
    var testo: String
    var larga: CGFloat
    var alta: CGFloat = Misure.lettere
    var colore = Color.inchiostro
    /// Le righe si decidono sulla larghezza più stretta, così allargandosi la parola non cambia disposizione.
    var minima: CGFloat?
    var body: some View {
        let righe = Lettere.spezza(testo, in: CGSize(width: minima ?? larga, height: alta))
        // La virgola scende sotto la riga: le si lascia il posto, così non tocca quello che viene dopo.
        Parola(righe: righe).fill(colore).frame(width: max(0, larga), height: alta).padding(.bottom, righe.last?.contains(",") == true ? Lettere.altezza(alta, righe: righe) * 0.2 : 0).accessibilityHidden(true)
    }
}

/// La riga di Largo: a sinistra la parola, a destra le foto che la stringono. Più è fatto, più la parola è larga.
struct RigaLarga: View {
    var parola: String
    var sotto: String
    var quota = 0.0
    var foto: [String] = []
    /// Una stampa al posto delle foto, per quello che foto non ne ha: posta, documenti, contatti.
    var stampa: String?
    var grande = false
    /// Da dove parte l'apertura del mazzo.
    var sorgente: (id: String, spazio: Namespace.ID)?
    /// Quello che dice VoiceOver, se la parola scritta è abbreviata.
    var nome: String?
    @Environment(Navigatore.self) private var guida
    @Environment(\.dynamicTypeSize) private var corpo
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var vista: Double?

    var body: some View {
        let larga = Misure.parola(vista ?? quota), alta = grande ? Misure.lettereGrandi : Misure.lettere
        VStack(alignment: .leading, spacing: 8) {
            Scritta(testo: parola, larga: larga, alta: alta, minima: Misure.stretta)
            Text(sotto).font(.subheadline.weight(.medium)).foregroundStyle(Color.inchiostro).lineLimit(corpo.isAccessibilitySize ? 3 : 1).minimumScaleFactor(corpo.isAccessibilitySize ? 0.8 : 0.72)
                .frame(width: vuota ? Misure.piena : larga, alignment: .leading).contentTransition(.numericText())
        }
        .padding(.leading, Misure.margine).padding(.top, 16).padding(.bottom, 14)
        .frame(width: Misure.larghezza, alignment: .topLeading).frame(minHeight: grande ? Misure.rigaGrande : Misure.riga, alignment: .top)
        .background(alignment: .topLeading) { if !vuota { destra.offset(x: Misure.margine * 2 + larga) } }
        .clipped().contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(nome ?? parola), \(sotto)").accessibilityAddTraits(.isButton)
        .onAppear { vista = quota }
        // Mentre è aperto un mazzo la riga aspetta: si allarga quando si torna a guardarla.
        .onChange(of: quota) { aggiorna() }
        .onChange(of: guida.coperta) { aggiorna() }
    }

    private var vuota: Bool { foto.isEmpty && stampa == nil }

    private func aggiorna() {
        guard !guida.coperta, vista != quota else { return }
        if fermo { vista = quota } else { withAnimation(.spinta.delay(0.3)) { vista = quota } }
    }

    @ViewBuilder private var destra: some View {
        if let stampa {
            // A misura naturale: ridotto, il retino farebbe macchie.
            Color.clear.frame(width: Misure.foto).overlay { Image(stampa).foregroundStyle(Color.inchiostro) }.clipped().accessibilityHidden(true)
        } else {
            let una = grande || foto.count == 1, lato = una ? Misure.foto : (Misure.foto / 2).rounded(.up)
            let fila = HStack(spacing: 0) { ForEach(foto.prefix(una ? 1 : 3), id: \.self) { Foto(id: $0).frame(width: lato) } }
            if let sorgente { fila.matchedTransitionSource(id: sorgente.id, in: sorgente.spazio) { $0.clipShape(.rect(cornerRadius: 0)) } } else { fila }
        }
    }
}

/// Il comando principale: una lastra d'inchiostro a tutta larghezza, attaccata al fondo. Rossa solo quando elimina.
@MainActor struct Lastra: View {
    var testo: String
    var ruolo: ButtonRole?
    var lavora = false
    var secondaria = false
    /// Dentro una pagina che scorre la lastra non tocca il fondo dello schermo.
    var alta: CGFloat = Misure.lastra
    var azione: () -> Void
    @Environment(\.isEnabled) private var attiva
    init(_ testo: String, ruolo: ButtonRole? = nil, lavora: Bool = false, secondaria: Bool = false, alta: CGFloat = Misure.lastra, azione: @escaping () -> Void) {
        self.testo = testo; self.ruolo = ruolo; self.lavora = lavora; self.secondaria = secondaria; self.alta = alta; self.azione = azione
    }
    private var sopra: Color { ruolo == .destructive ? .white : secondaria ? .sullaLastraDue : .sullaLastra }
    var body: some View {
        Button(role: ruolo, action: azione) {
            ZStack {
                Parola(testo).fill(sopra).frame(height: Misure.lettereLastra).padding(.horizontal, Misure.margine).opacity(lavora ? 0 : attiva ? 1 : 0.38)
                if lavora { ProgressView().tint(sopra) }
            }.frame(maxWidth: .infinity).frame(height: alta).contentShape(.rect)
        }
        .buttonStyle(Premuta()).accessibilityLabel(testo).disabled(lavora)
        .background(ruolo == .destructive ? Color.via : secondaria ? .lastraDue : .lastra)
    }
}

/// Un comando scritto: niente cornici, ma abbastanza grande da toccarlo senza mirare.
struct Comando: View {
    var testo: String
    /// Una parola corta si appoggia al bordo su cui sta, altrimenti resta staccata dal margine.
    var lato = Alignment.center
    var azione: () -> Void
    @Environment(\.isEnabled) private var attivo
    init(_ testo: String, lato: Alignment = .center, azione: @escaping () -> Void) { self.testo = testo; self.lato = lato; self.azione = azione }
    var body: some View { Button(action: azione) { Text(testo).comando(attivo, lato) }.buttonStyle(Premuta()) }
}
extension View {
    func comando(_ attivo: Bool = true, _ lato: Alignment = .center) -> some View { font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(Color.inchiostro.opacity(attivo ? 1 : 0.4)).frame(minWidth: 44, minHeight: Misure.testata, alignment: lato).contentShape(.rect) }
    /// Le didascalie: stesso inchiostro, un po' più leggero.
    func didascalia() -> some View { font(.footnote.weight(.medium)).foregroundStyle(Color.inchiostro.opacity(0.75)) }
}

/// In cima a un mazzo: quante cose hai segnato e che fine fanno. Due righe, come la data e il conto accanto.
struct DaRivedere: View {
    var quante: Int
    var fine = "da eliminare"
    var azione: () -> Void
    var body: some View {
        Button(action: azione) {
            VStack(alignment: .trailing, spacing: 0) {
                Text("Rivedi").font(.subheadline.weight(.semibold))
                Text("\(Formati.numero(quante)) \(fine)").font(.footnote.weight(.medium)).monospacedDigit().contentTransition(.numericText())
            }.lineLimit(1).foregroundStyle(Color.inchiostro.opacity(quante > 0 ? 1 : 0.4)).frame(minWidth: 44, minHeight: Misure.testata, alignment: .trailing).contentShape(.rect)
        }.buttonStyle(Premuta()).disabled(quante == 0).accessibilityLabel("Rivedi, \(Formati.numero(quante)) \(fine)").accessibilityIdentifier("apri-cestino")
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
            Comando("Annulla", azione: azione).accessibilityIdentifier("rimetti")
        }.lineLimit(1).foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine)
    }
}

/// Titolo di una sezione, con un eventuale comando a destra.
struct TitoloSezione<D: View>: View {
    var testo: String
    @ViewBuilder var destra: D
    init(_ testo: String, @ViewBuilder destra: () -> D = { EmptyView() }) { self.testo = testo; self.destra = destra() }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(testo).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            destra
        }.foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).frame(minHeight: Misure.testata, alignment: .bottom).padding(.bottom, 2)
    }
}

/// Il varco che si apre accanto a una foto spinta via, con scritto che cosa le succede. Le lettere salgono dal basso, come sul dorso di un libro.
struct Varco: View {
    var testo: String
    var colore: Color
    /// Quanto è aperto e quanto è alto.
    var aperto: CGFloat
    var alto: CGFloat
    var body: some View {
        let m = min(9, aperto * 0.1), spessa = max(0, aperto - m * 2), lunga = max(0, alto - m * 1.2)
        Parola(testo, tira: 9).fill(colore).frame(width: lunga, height: spessa).rotationEffect(.degrees(-90)).frame(width: aperto, height: alto).accessibilityHidden(true)
    }
}

/// Due parole sopra una foto: su inchiostro pieno, si leggono su qualunque immagine.
struct Targa: View {
    var testo: String
    init(_ testo: String) { self.testo = testo }
    var body: some View { Text(testo).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).foregroundStyle(Color.sullaLastra).padding(.horizontal, 7).padding(.vertical, 4).background(Color.lastra) }
}

/// Una linea d'inchiostro che dice a che punto è un lavoro.
struct Avanzamento: View {
    var quota: Double
    var body: some View {
        Rectangle().fill(Color.inchiostro.opacity(0.2)).frame(height: 6).overlay(alignment: .leading) { GeometryReader { g in Rectangle().fill(Color.inchiostro).frame(width: g.size.width * min(1, max(0, quota))) } }
            .animation(.quieta, value: quota).accessibilityElement().accessibilityLabel("Avanzamento").accessibilityValue("\(Int(quota * 100)) per cento")
    }
}

/// Quando non c'è niente: una parola larga quanto la pagina, perché lo spazio è tutto libero.
struct Libero<C: View>: View {
    var parola: String
    var testo: String
    @ViewBuilder var comandi: C
    init(_ parola: String, _ testo: String, @ViewBuilder comandi: () -> C = { EmptyView() }) { self.parola = parola; self.testo = testo; self.comandi = comandi() }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Scritta(testo: parola, larga: Misure.piena)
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
    var torna: () -> Void = {}
    @ViewBuilder var destra: D
    var body: some View {
        TrePosti {
            HStack { if let indietro { Comando(indietro, azione: torna).accessibilityIdentifier(id) } else if let sinistra { Text(sinistra).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8) } }
            HStack { if let titolo { Text(titolo).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).opacity(mostra ? 1 : 0).accessibilityHidden(!mostra).accessibilityAddTraits(.isHeader) } }
            HStack { destra }
        }
        .foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).frame(height: Misure.testata).background(Color.carta)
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
    var titolo: String?, dopo: Bool, indietro: String?, id: String, sinistra: String?
    var torna: () -> Void
    var destra: D
    @State private var scorso = false
    func body(content: Content) -> some View {
        guardato(content).safeAreaInset(edge: .top, spacing: 0) { Testata(indietro: indietro, id: id, titolo: titolo, mostra: !dopo || scorso, sinistra: sinistra, torna: torna, destra: { destra }) }
    }
    @ViewBuilder private func guardato(_ c: Content) -> some View {
        if dopo { c.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 60 } action: { _, x in withAnimation(.quieta) { scorso = x } } } else { c }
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
