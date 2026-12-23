import SwiftUI
import UIKit
import Nucleo

extension Font {
    /// San Francisco nella versione larga: la voce dell'app, solo per titoli e cifre.
    static func largo(_ stile: Font.TextStyle, _ peso: Font.Weight = .bold) -> Font { .system(stile, weight: peso).width(.expanded) }
    static func largo(_ corpo: CGFloat, _ peso: Font.Weight = .bold) -> Font { .system(size: corpo, weight: peso).width(.expanded) }
}

enum Misure {
    static let margine: CGFloat = 20
    /// Spazio fra una fascia e l'altra: una fessura, non un bordo.
    static let fessura: CGFloat = 2
    static let angolo: CGFloat = 26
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
}

/// Ombra scura sfumata sotto il testo sopra una foto, come in Foto e in TV: serve solo a leggere.
struct Velo: View {
    var forza = 0.55
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(forza * 0.45), location: 0.5), .init(color: .black.opacity(forza), location: 1)], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
    }
}

/// Riga che si scurisce appena mentre la si tocca, senza cambiare dimensione al contenuto.
struct Premuta: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { Color.black.opacity(configuration.isPressed ? 0.22 : 0).allowsHitTesting(false) }
            .animation(configuration.isPressed ? nil : .easeOut(duration: 0.25), value: configuration.isPressed)
    }
}

/// Pulsante principale a tutta larghezza.
struct PulsanteGrande: View {
    var testo: String
    var ruolo: ButtonRole?
    var lavora = false
    var azione: () -> Void
    @Environment(\.colorScheme) private var aspetto
    init(_ testo: String, ruolo: ButtonRole? = nil, lavora: Bool = false, azione: @escaping () -> Void) { self.testo = testo; self.ruolo = ruolo; self.lavora = lavora; self.azione = azione }
    var body: some View {
        // Fondo e testo decisi insieme: presi da due parti diverse, sulle schermate sempre scure diventavano nero su nero.
        let (fondo, testoColore): (Color, Color) = ruolo == .destructive ? (.red, .white) : aspetto == .dark ? (.white, .black) : (.black, .white)
        Button(role: ruolo, action: azione) {
            ZStack {
                Text(testo).opacity(lavora ? 0 : 1).contentTransition(.numericText())
                if lavora { ProgressView().tint(testoColore) }
            }
            .font(.headline).foregroundStyle(testoColore)
            .frame(maxWidth: .infinity, minHeight: 34).lineLimit(1).minimumScaleFactor(0.7)
        }
        .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
        .tint(fondo)
        .disabled(lavora)
    }
}

/// La scelta meno comune accanto a quella principale: stesse misure, senza fondo pieno.
struct PulsanteSecondario: View {
    var testo: String
    var azione: () -> Void
    @Environment(\.isEnabled) private var attivo
    init(_ testo: String, azione: @escaping () -> Void) { self.testo = testo; self.azione = azione }
    var body: some View {
        Button(action: azione) { Text(testo).font(.headline).foregroundStyle(attivo ? .primary : .tertiary).frame(maxWidth: .infinity, minHeight: 34).lineLimit(1).minimumScaleFactor(0.7) }
            .buttonStyle(.glass).buttonBorderShape(.capsule).controlSize(.large)
    }
}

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
