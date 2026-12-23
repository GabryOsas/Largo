import SwiftUI
import UIKit
import Nucleo

extension Font {
    /// San Francisco nella versione larga: solo per le grandi cifre e per i titoli sopra le fotografie. Tutto il resto è il carattere di sistema.
    static func largo(_ stile: Font.TextStyle, _ peso: Font.Weight = .bold) -> Font { .system(stile, weight: peso).width(.expanded) }
    static func largo(_ corpo: CGFloat, _ peso: Font.Weight = .bold) -> Font { .system(size: corpo, weight: peso).width(.expanded) }
}

/// I titoli crescono con il testo scelto nelle impostazioni di iOS, ma non tanto da uscire dalla fotografia.
private struct TitoloLargo: ViewModifier {
    var corpo: CGFloat, peso: Font.Weight
    @ScaledMetric(relativeTo: .largeTitle) private var scala = 1.0
    func body(content: Content) -> some View { content.font(.largo(corpo * min(1.5, max(0.9, scala)), peso)) }
}
extension View { func largo(_ corpo: CGFloat, _ peso: Font.Weight) -> some View { modifier(TitoloLargo(corpo: corpo, peso: peso)) } }

@MainActor enum Misure {
    /// Lo stesso margine che iOS dà a titoli ed elenchi, così tutto parte dalla stessa riga.
    static let margine: CGFloat = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height) >= 414 ? 20 : 16
    /// Fra una scheda e l'altra.
    static let spazio: CGFloat = 12
    /// Fra le foto di una griglia fitta.
    static let fessura: CGFloat = 2
    static let angolo: CGFloat = 24
    /// Riquadri nelle griglie e nei caroselli.
    static let angoloMedio: CGFloat = 16
    /// Miniature nelle righe.
    static let angoloPiccolo: CGFloat = 10
}

extension Color {
    /// I tre colori dell'icona: il blu è quello che resta, il giallo quello che se ne può andare.
    static let resta = Color(red: 0.18, green: 0.56, blue: 0.93)
    static let libera = Color(red: 1, green: 0.80, blue: 0.20)
}

extension Animation {
    /// Molla breve per i gesti, senza rimbalzi vistosi.
    static let gesto = Animation.spring(response: 0.34, dampingFraction: 0.86)
    static let quieta = Animation.smooth(duration: 0.3)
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

/// Ombra scura sfumata sotto il testo sopra una foto, come in Foto e in TV: serve solo a leggere.
struct Velo: View {
    var forza = 0.55
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(forza * 0.45), location: 0.5), .init(color: .black.opacity(forza), location: 1)], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
    }
}

/// Una scheda premuta si stringe appena, come in App Store.
struct Premuta: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var fermo
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !fermo ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.snappy(duration: 0.22), value: configuration.isPressed)
    }
}

/// Pulsante principale a tutta larghezza.
struct PulsanteGrande: View {
    var testo: String
    var ruolo: ButtonRole?
    var lavora = false
    var azione: () -> Void
    init(_ testo: String, ruolo: ButtonRole? = nil, lavora: Bool = false, azione: @escaping () -> Void) { self.testo = testo; self.ruolo = ruolo; self.lavora = lavora; self.azione = azione }
    var body: some View {
        Button(role: ruolo, action: azione) {
            ZStack {
                Text(testo).opacity(lavora ? 0 : 1).contentTransition(.numericText())
                if lavora { ProgressView().tint(.white) }
            }
            .font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.7)
        }
        .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
        .tint(ruolo == .destructive ? .red : .blue)
        .disabled(lavora)
    }
}

/// La scelta meno comune accanto a quella principale: stesse misure, senza fondo pieno.
struct PulsanteSecondario: View {
    var testo: String
    var ruolo: ButtonRole?
    var azione: () -> Void
    @Environment(\.isEnabled) private var attivo
    init(_ testo: String, ruolo: ButtonRole? = nil, azione: @escaping () -> Void) { self.testo = testo; self.ruolo = ruolo; self.azione = azione }
    var body: some View {
        Button(role: ruolo, action: azione) { Text(testo).font(.headline).foregroundStyle(!attivo ? AnyShapeStyle(.tertiary) : ruolo == .destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary)).frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.7) }
            .buttonStyle(.glass).buttonBorderShape(.capsule).controlSize(.large)
    }
}

/// Che cosa hai appena tenuto, con il modo per tornare indietro.
struct RigaAnnulla: View {
    var testo: String
    var azione: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(testo).contentTransition(.numericText())
            Spacer(minLength: 0)
            Button("Annulla", action: azione).fontWeight(.semibold).accessibilityIdentifier("rimetti")
        }.font(.subheadline).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 4)
    }
}

/// Titolo di una sezione, con un eventuale comando a destra.
struct TitoloSezione<D: View>: View {
    var testo: String
    @ViewBuilder var destra: D
    init(_ testo: String, @ViewBuilder destra: () -> D = { EmptyView() }) { self.testo = testo; self.destra = destra() }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(testo).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            destra
        }.padding(.horizontal, Misure.margine)
    }
}

/// Fotografia con il testo sopra: per ciò che si apre e si comincia. L'altezza la decide chi la usa.
struct CartaFoto<T: View>: View {
    var copertina: String?
    var velo = 0.62
    @ViewBuilder var testo: T
    var body: some View {
        Foto(id: copertina)
            .overlay { Velo(forza: velo) }
            .overlay(alignment: .bottomLeading) { testo.sopraFoto().frame(maxWidth: .infinity, alignment: .leading).padding(16) }
            .clipShape(.rect(cornerRadius: Misure.angolo, style: .continuous))
            .contentShape(.rect(cornerRadius: Misure.angolo, style: .continuous))
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

/// Fotografia quadrata con il nome sotto: per mesi e album.
struct Tessera: View {
    var copertina: String?
    var nome: String
    var sotto: String
    /// Quanto è già stato visto, da 0 a 1; niente barra se non è cominciato.
    var avanzamento: Double?
    var finita = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Foto(id: copertina).aspectRatio(1, contentMode: .fit)
                .saturation(finita ? 0 : 1).opacity(finita ? 0.5 : 1)
                .overlay {
                    if let avanzamento, !finita {
                        ZStack(alignment: .bottom) {
                            Velo(forza: 0.5)
                            Capsule().fill(.white.opacity(0.4)).frame(height: 5)
                                .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(.white).frame(width: max(5, g.size.width * avanzamento)) } }
                                .padding(12)
                        }
                    }
                }
                .overlay(alignment: .bottomTrailing) { if finita { Image(systemName: "checkmark.circle.fill").font(.title2).symbolRenderingMode(.palette).foregroundStyle(.white, .green).padding(10) } }
                .clipShape(.rect(cornerRadius: Misure.angoloMedio, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(nome).font(.headline).foregroundStyle(finita ? .secondary : .primary)
                Text(sotto).font(.subheadline).foregroundStyle(.secondary).contentTransition(.numericText())
            }.lineLimit(1).minimumScaleFactor(0.8)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

/// Miniatura di una riga.
struct Miniatura: View {
    var id: String?
    var lato: CGFloat = 52
    var body: some View { Foto(id: id).frame(width: lato, height: lato).clipShape(.rect(cornerRadius: Misure.angoloPiccolo, style: .continuous)) }
}

/// Solo il simbolo, sempre nello stesso riquadro: i pulsanti tondi vicini restano della stessa grandezza anche se una nota è più stretta di una griglia.
struct SoloSimbolo: LabelStyle {
    @ScaledMetric(relativeTo: .title3) private var lato = 26
    func makeBody(configuration: Configuration) -> some View { configuration.icon.frame(width: lato, height: lato) }
}
extension LabelStyle where Self == SoloSimbolo { static var simbolo: SoloSimbolo { SoloSimbolo() } }

extension View {
    /// Testo bianco leggibile sopra qualunque foto.
    func sopraFoto() -> some View { foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 6, y: 1) }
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
    var ora: String { formatted(.dateTime.hour().minute().locale(Locale(identifier: "it_IT"))) }
}
