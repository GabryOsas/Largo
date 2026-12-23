import SwiftUI
import Nucleo

/// Impostazioni dell'utente, salvate appena cambiano.
@MainActor @Observable final class Preferenze {
    static let condivise = Preferenze()

    enum Ordine: String, CaseIterable { case data, peso, numero }
    enum Tema: String, CaseIterable { case sistema, chiaro, scuro }

    var ordineMesi: Ordine { didSet { d.set(ordineMesi.rawValue, forKey: "ordineMesi") } }
    var primaLeVecchie: Bool { didSet { d.set(primaLeVecchie, forKey: "primaLeVecchie") } }
    var raggruppaSimili: Bool { didSet { d.set(raggruppaSimili, forKey: "raggruppaSimili") } }
    var severita: Severita { didSet { d.set(severita.rawValue, forKey: "severita") } }
    var vibrazione: Bool { didSet { d.set(vibrazione, forKey: "vibrazione") } }
    var videoMuti: Bool { didSet { d.set(videoMuti, forKey: "videoMuti") } }
    /// Secondi prima di tenere la foto e passare oltre da solo; 0 = spento.
    var avanzamento: Int { didSet { d.set(avanzamento, forKey: "avanzamento") } }
    var tema: Tema { didSet { d.set(tema.rawValue, forKey: "tema") } }
    var promemoria: Bool { didSet { d.set(promemoria, forKey: "promemoria") } }
    /// Minuti dalla mezzanotte.
    var oraPromemoria: Int { didSet { d.set(oraPromemoria, forKey: "oraPromemoria") } }
    var totali: Totali { didSet { salva(totali, "totali") } }
    /// Quante volte hai eliminato qualcosa: all'inizio il mazzo ricorda che la conferma arriva alla fine.
    var pulizie: Int { didSet { d.set(pulizie, forKey: "pulizie") } }
    var serie: Serie { didSet { salva(serie, "serie") } }

    @ObservationIgnored private let d = UserDefaults.standard

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: ["primaLeVecchie": true, "raggruppaSimili": true, "severita": 1, "vibrazione": true, "videoMuti": true, "oraPromemoria": 19 * 60])
        ordineMesi = Ordine(rawValue: d.string(forKey: "ordineMesi") ?? "") ?? .data
        primaLeVecchie = d.bool(forKey: "primaLeVecchie")
        raggruppaSimili = d.bool(forKey: "raggruppaSimili")
        severita = Severita(rawValue: d.integer(forKey: "severita")) ?? .equilibrata
        vibrazione = d.bool(forKey: "vibrazione")
        videoMuti = d.bool(forKey: "videoMuti")
        avanzamento = d.integer(forKey: "avanzamento")
        tema = Tema(rawValue: d.string(forKey: "tema") ?? "") ?? .sistema
        promemoria = d.bool(forKey: "promemoria")
        oraPromemoria = d.integer(forKey: "oraPromemoria")
        pulizie = d.integer(forKey: "pulizie")
        totali = Self.leggi("totali") ?? Totali()
        serie = Self.leggi("serie") ?? Serie()
    }

    var schema: ColorScheme? { switch tema { case .sistema: nil; case .chiaro: .light; case .scuro: .dark } }

    private func salva<T: Encodable>(_ v: T, _ k: String) { if let x = try? JSONEncoder().encode(v) { d.set(x, forKey: k) } }
    private static func leggi<T: Decodable>(_ k: String) -> T? { UserDefaults.standard.data(forKey: k).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
}
