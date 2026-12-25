import SwiftUI
import Nucleo

/// Una sessione di swipe: le carte da decidere, dove sei arrivato e che cosa hai scelto.
@MainActor @Observable final class Mazzo: Identifiable {
    enum Origine: Hashable, Codable { case giorno, recenti, caso, mese(Mese), album(String, String), dopo, categoria(Categoria), scelte(String, [String]), obiettivo(Navigatore.Traguardo) }

    enum Carta: Identifiable, Equatable {
        case singola(String), gruppo(Gruppo)
        var id: String { switch self { case let .singola(x): x; case let .gruppo(g): "g" + g.id } }
        var voci: [String] { switch self { case let .singola(x): [x]; case let .gruppo(g): g.voci } }
    }

    enum Verso { case sinistra, destra, su }

    let id = UUID()
    let origine: Origine
    let titolo: String
    private(set) var carte: [Carta] = []
    private(set) var indice = 0
    /// Da che parte è uscita ogni carta: annullando rientra da lì.
    private(set) var uscite: [String: Verso] = [:]
    /// Carte decise prima di aprire il mazzo: stanno davanti alla prima da decidere, così si torna indietro anche su quelle.
    private var passate = Set<String>()
    private(set) var pronto = false
    private(set) var viste: [String] = []
    /// Con un traguardo: quanto pesa ogni foto segnata finora, e il piano che si corregge a ogni scelta.
    private var contate: [String: Int64] = [:]
    var liberati: Int64 { contate.values.reduce(0, +) }
    private var piano = Piano()
    private var passi: [String: Piano.Passo] = [:]
    /// Per ogni carta decisa, com'era il piano prima: serve per annullare.
    private var storia: [String: Piano] = [:]
    private unowned let libreria: Libreria
    /// Le foto con cui è stato aperto, nel loro ordine.
    private var elenco: [String] = []

    /// Con una `ripresa` il mazzo torna quello di prima: stesse foto, stesso punto, stesso conto.
    init(_ o: Origine, _ l: Libreria, ripresa: Ripresa? = nil) {
        origine = o; libreria = l
        titolo = switch o {
        case .giorno: "In questo giorno"
        case .recenti: "Recenti"
        case .caso: "A caso"
        case let .mese(m): "\(Formati.mese(m.mese)) \(m.anno)"
        case let .album(_, t): t
        case .dopo: "Da decidere"
        case let .categoria(c): c.titolo
        case let .scelte(t, _): t
        case .obiettivo: "Libera spazio"
        }
        l.decisioni.chiudiPassi()
        if let r = ripresa { contate = r.contate.filter { l.scelta($0.key) == .elimina }; viste = r.viste.filter { l.asset[$0] != nil } }
        if let r = ripresa, !r.ids.isEmpty { componi(r.ids.filter { l.asset[$0] != nil }); return }
        switch o {
        case let .album(id, _): Task { componi(await l.voci(album: id)) }
        case .obiettivo:
            piano = l.piano
            passi = Dictionary(piano.passi.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            carte = piano.ordina(piano.passi, mancano: mancano).map(Self.carta)
            pronto = true
        default: componi(ids())
        }
    }

    /// La parola scritta sopra le carte.
    var parola: String {
        switch origine { case .giorno: "Oggi"; case let .mese(m): Formati.mese(m.mese); case let .categoria(c): c.parola; default: titolo }
    }

    /// Identifica la riga da cui si apre, per l'animazione.
    var sorgente: String {
        switch origine { case .giorno: "giorno"; case .recenti: "recenti"; case .caso: "caso"; case let .mese(m): m.id; case let .album(id, _): id; case .dopo: "dopo"; case let .categoria(c): c.id; case let .scelte(t, _): t; case .obiettivo: "obiettivo" }
    }

    private func ids() -> [String] {
        switch origine {
        case .giorno: libreria.giorno.flatMap { $0.voci.map(\.id) }
        case .recenti: libreria.recenti
        case .caso: Raccolte.aCaso(libreria.voci, quante: 30, scelte: libreria.decisioni.scelta, calendario: libreria.calendario, seme: UInt64.random(in: 1 ... .max))
        case let .mese(m): (libreria.fasce.first { $0.mese == m }?.voci ?? []).inOrdine(Preferenze.condivise.primaLeVecchie)
        case .album: []
        case .dopo: libreria.dopo
        case let .categoria(c): libreria.daRivedere(c)
        case let .scelte(_, v): v
        case .obiettivo: []
        }
    }

    /// Come si ritrova se iOS chiude l'app per fare posto a un'altra.
    var ripresa: Ripresa { Ripresa(origine: origine, ids: elenco, contate: contate, viste: viste, quando: Date()) }

    private func componi(_ tutte: [String]) {
        elenco = tutte
        let d = libreria.decisioni
        let aperte = tutte.filter { let s = d.scelta($0); return s == .nessuna || s == .dopo }
        if Preferenze.condivise.raggruppaSimili, origine != .dopo {
            let presenti = Set(aperte)
            var casa: [String: Gruppo] = [:]
            for g in libreria.inventario.copie + libreria.inventario.simili {
                let v = g.voci.filter { presenti.contains($0) && casa[$0] == nil }
                guard v.count > 1 else { continue }
                let k = v.count == g.voci.count ? g : Gruppo(voci: v, migliore: v.contains(g.migliore) ? g.migliore : v[0], motivi: v.contains(g.migliore) ? g.motivi : [], stessaImmagine: g.stessaImmagine)
                for x in v { casa[x] = k }
            }
            var usati = Set<String>()
            carte = aperte.compactMap { id in
                guard let g = casa[id] else { return .singola(id) }
                return usati.insert(g.id).inserted ? .gruppo(g) : nil
            }
        } else { carte = aperte.map { .singola($0) } }
        let daVedere = carte.count
        if origine != .dopo {
            let aperteSet = Set(aperte), prima = tutte.filter { !aperteSet.contains($0) }
            for id in prima { uscite[id] = d.scelta(id) == .elimina ? .sinistra : .destra }
            passate = Set(prima); carte = prima.map { .singola($0) } + carte; indice = prima.count
        }
        pronto = true
        if daVedere == 0, origine == .giorno { libreria.completaGiorno() }
    }

    var carta: Carta? { carte.indices.contains(indice) ? carte[indice] : nil }
    var finito: Bool { pronto && (indice >= carte.count || raggiunto) }

    // MARK: Traguardo

    var traguardo: Int64? { if case let .obiettivo(.byte(b)) = origine { b } else { nil } }
    /// Perché questa carta è fra le cose da eliminare, e quanto libera.
    var motivo: String? {
        guard let p = carta.flatMap({ passi[$0.voci[0]] }) else { return nil }
        let t = switch p.tipo {
        case .copie: "Copie identiche"; case .simili: "Foto simili"; case .video: "Video pesante"; case .registrazione: "Registrazione schermo"; case .scaduto: "Screenshot scaduto"
        case .screenshot: "Screenshot"; case .difettosa: "Venuta male"; case .ricevuta: "Da chat o web"; case .documento: "Scontrino o documento"; case .abitudine: "Di solito la elimini"
        }
        return "\(t), \(Peso.testo(p.byte, esatto: libreria.peso(p.voci).esatto))"
    }
    var raggiunto: Bool { traguardo.map { liberati >= $0 } ?? false }
    private var mancano: Int64 { traguardo.map { max(0, $0 - liberati) } ?? .max }
    private static func carta(_ p: Piano.Passo) -> Carta { p.gruppo.map(Carta.gruppo) ?? .singola(p.voci[0]) }

    /// Conta quanto si è liberato e rimette in ordine quello che manca. La carta che si sta già scoprendo resta dov'è.
    private func aggiornaPiano(_ c: Carta, _ s: [(String, Scelta)]) {
        var via: Int64 = 0
        for (id, x) in s where x == .elimina { let b = libreria.voce(id)?.peso ?? 0; contate[id] = b; via += b }
        storia[c.id] = piano
        guard let p = passi[c.voci[0]] else { return }
        piano.registra(p, quota: Double(via) / Double(max(1, p.byte)))
        guard indice + 1 < carte.count else { return }
        let resto = carte.dropFirst(indice + 1).compactMap { passi[$0.voci[0]] }
        carte = Array(carte.prefix(indice + 1)) + piano.ordina(resto, mancano: mancano).map(Self.carta)
    }
    var decise: Int { carte.prefix(indice).reduce(0) { $0 + $1.voci.count } }
    var totale: Int { carte.reduce(0) { $0 + $1.voci.count } }
    /// Tutto quello che sta prima di dove sei arrivato, deciso adesso o un'altra volta.
    var percorse: [String] { carte.prefix(indice).flatMap(\.voci) }
    /// Le carte da tenere sullo schermo: due già uscite, quella attuale e le due successive.
    var finestra: [(posizione: Int, carta: Carta)] {
        guard !carte.isEmpty else { return [] }
        return (max(0, indice - 2)..<min(carte.count, indice + 3)).map { ($0 - indice, carte[$0]) }
    }

    func decidi(_ s: Scelta) {
        guard let c = carta else { return }
        chiudi(c, c.voci.map { ($0, s) }, s == .elimina ? .sinistra : s == .tieni ? .destra : .su)
    }

    /// In un gruppo: resta questa, le altre vanno fra quelle da eliminare. Le preferite non si toccano.
    func tieniSolo(_ id: String) {
        guard case let .gruppo(g)? = carta else { return }
        chiudi(.gruppo(g), g.voci.map { ($0, $0 == id || libreria.voce($0)?.preferita == true ? .tieni : .elimina) }, .sinistra)
    }

    private func chiudi(_ c: Carta, _ s: [(String, Scelta)], _ v: Verso) {
        libreria.decidi(s)
        uscite[c.id] = v
        viste += c.voci
        indice += 1
        if case .obiettivo = origine { aggiornaPiano(c, s) }
        if finito, origine == .giorno { libreria.completaGiorno() }
    }

    var annullabile: Bool { indice > 0 }

    func annulla() {
        guard annullabile else { return }
        indice -= 1
        let c = carte[indice]
        // Decisa un'altra volta: non c'è un gesto da disfare, la foto torna da decidere.
        if passate.remove(c.id) != nil { libreria.ripensa(c.voci); uscite[c.id] = nil; return }
        libreria.annulla()
        if let x = storia.removeValue(forKey: c.id) { piano = x }
        for v in c.voci { contate[v] = nil }
        viste.removeLast(min(c.voci.count, viste.count))
        uscite[c.id] = nil
    }

    /// Toglie dal mazzo ciò che è stato eliminato nel frattempo.
    func aggiorna() {
        // Quelle a cui hai detto Tieni aprendo il cestino non liberano più niente. A traguardo raggiunto il mazzo è chiuso e non si riapre da solo.
        if !finito { for id in Array(contate.keys) where libreria.asset[id] != nil && libreria.scelta(id) != .elimina { contate[id] = nil } }
        func viva(_ c: Carta) -> Carta? {
            switch c {
            case let .singola(id): return libreria.asset[id] == nil ? nil : c
            case let .gruppo(g):
                let v = g.voci.filter { libreria.asset[$0] != nil }
                if v.count == g.voci.count { return c }
                return v.isEmpty ? nil : v.count == 1 ? .singola(v[0]) : .gruppo(Gruppo(voci: v, migliore: v.contains(g.migliore) ? g.migliore : v[0], motivi: [], stessaImmagine: g.stessaImmagine))
            }
        }
        let prima = carte.prefix(indice).compactMap(viva), dopo = carte.dropFirst(indice).compactMap(viva)
        guard prima.count + dopo.count != carte.count || prima + dopo != carte else { return }
        carte = prima + dopo; indice = prima.count
        viste.removeAll { libreria.asset[$0] == nil }
    }
}

/// Il mazzo lasciato aperto. iOS chiude le app in sottofondo quando gli serve memoria: riaprendo Largo si riparte da qui, non dall'inizio.
struct Ripresa: Codable, Sendable {
    var origine: Mazzo.Origine, ids: [String], contate: [String: Int64], viste: [String], quando: Date
    private static let file = URL.applicationSupportDirectory.appendingPathComponent("Largo/mazzo.json")
    /// Una scrittura per volta, nell'ordine in cui arrivano e lontano dai gesti.
    private static let coda = DispatchQueue(label: "largo.mazzo", qos: .utility)

    static func leggi() -> Ripresa? {
        guard let d = try? Data(contentsOf: file), let r = try? JSONDecoder().decode(Ripresa.self, from: d), Date().timeIntervalSince(r.quando) < 86_400 else { return nil }
        // I ricordi di ieri non sono quelli di oggi.
        return r.origine == .giorno && !Calendar.current.isDateInToday(r.quando) ? nil : r
    }
    func salva() { Self.coda.async { try? JSONEncoder().encode(self).write(to: Self.file, options: .atomic) } }
    static func togli() { coda.async { try? FileManager.default.removeItem(at: file) } }
}

extension Array where Element == String {
    func inOrdine(_ primaLeVecchie: Bool) -> [String] { primaLeVecchie ? self : Array(reversed()) }
}

extension Categoria {
    /// Quelle che si propongono nella schermata Spazio.
    static let proposteInOrdine: [Categoria] = [.proposte, .copie, .simili, .video, .screenshot, .registrazioni, .difettose, .ricevute, .servizio, .live]
    var titolo: String {
        switch self {
        case .copie: "Copie identiche"; case .simili: "Scatti simili"; case .video: "Video pesanti"; case .screenshot: "Screenshot"
        case .registrazioni: "Registrazioni schermo"; case .difettose: "Venute male"; case .ricevute: "Da chat e web"; case .servizio: "Scontrini e documenti"
        case .live: "Live Photo"; case .proposte: "Secondo le tue scelte"
        }
    }
    /// Il nome scritto in grande nelle righe, dove lo spazio è poco.
    var parola: String { switch self { case .copie: "Doppioni"; case .simili: "Simili"; case .video: "Video"; case .ricevute: "Da chat"; case .proposte: "Le solite"; case .registrazioni: "Registrazioni"; case .servizio: "Scontrini"; default: titolo } }
}
