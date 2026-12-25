import Foundation

public enum Scelta: UInt8, Codable, Sendable, CaseIterable {
    case nessuna = 0, tieni = 1, elimina = 2, dopo = 3
}

public struct Decisione: Sendable, Equatable {
    public var scelta: Scelta
    public var quando: Date
    public init(_ scelta: Scelta, _ quando: Date) { self.scelta = scelta; self.quando = quando }
}

/// Tutte le scelte fatte, salvate subito a ogni gesto e annullabili una alla volta.
public final class ArchivioDecisioni {
    public private(set) var scelte: [String: Decisione] = [:]
    /// Elementi segnati ma non ancora eliminati, nell'ordine in cui li hai segnati.
    public private(set) var cestino: [String] = []
    public private(set) var dopo: [String] = []
    /// Ogni gesto è un passo: un gruppo deciso con un tocco si annulla con un tocco.
    private var passi: [[(id: String, prima: Decisione?)]] = []
    private let registro: Registro
    private var righeSuDisco = 0
    private static let massimoPassi = 500

    public init(url: URL) {
        registro = Registro(url: url)
        for riga in registro.leggi() {
            righeSuDisco += 1
            var l = Lettore(riga)
            guard let s = l.intero(UInt8.self).flatMap(Scelta.init(rawValue:)), let t = l.double(), let id = l.testo() else { continue }
            applica(id, s == .nessuna ? nil : Decisione(s, Date(timeIntervalSince1970: t)))
        }
        if righeSuDisco > 2_000, righeSuDisco > scelte.count * 3 { compatta() }
    }

    public func scelta(_ id: String) -> Scelta { scelte[id]?.scelta ?? .nessuna }
    public var annullabile: Bool { !passi.isEmpty }

    /// Registra una scelta sola o quelle di un intero gruppo come unico passo.
    public func decidi(_ nuove: [(String, Scelta)], quando: Date = Date()) {
        guard !nuove.isEmpty else { return }
        passi.append(nuove.map { ($0.0, scelte[$0.0]) })
        if passi.count > Self.massimoPassi { passi.removeFirst(passi.count - Self.massimoPassi) }
        for (id, s) in nuove { applica(id, s == .nessuna ? nil : Decisione(s, quando)) }
        scrivi(nuove.map(\.0))
    }

    public func decidi(_ id: String, _ s: Scelta, quando: Date = Date()) { decidi([(id, s)], quando: quando) }

    /// Cambia idea fuori dal mazzo, senza creare un gesto da annullare: "annulla" resta legato alle carte.
    public func correggi(_ ids: [String], _ s: Scelta, quando: Date = Date()) {
        guard !ids.isEmpty else { return }
        for id in ids { applica(id, s == .nessuna ? nil : Decisione(s, quando)) }
        scrivi(ids)
    }

    /// Torna indietro di un gesto e restituisce gli elementi toccati.
    @discardableResult public func annulla() -> [String] {
        guard let passo = passi.popLast() else { return [] }
        for (id, prima) in passo.reversed() { applica(id, prima) }
        scrivi(passo.map(\.id))
        return passo.map(\.id)
    }

    /// Da chiamare quando gli elementi non esistono più: non resta traccia da annullare.
    public func dimentica(_ ids: Set<String>) {
        let presenti = ids.filter { scelte[$0] != nil }
        for id in presenti { applica(id, nil) }
        passi = passi.compactMap { p in
            let q = p.filter { !ids.contains($0.id) }
            return q.isEmpty ? nil : q
        }
        scrivi(Array(presenti))
    }

    /// Toglie i passi annullabili: all'inizio di una nuova sessione non si deve poter annullare quella vecchia.
    public func chiudiPassi() { passi.removeAll() }

    public func azzera() {
        scelte = [:]; cestino = []; dopo = []; passi = []
        try? registro.riscrivi([]); righeSuDisco = 0
    }

    private func applica(_ id: String, _ nuova: Decisione?) {
        let prima = scelte[id]?.scelta
        if prima == .elimina, nuova?.scelta != .elimina { cestino.removeAll { $0 == id } }
        if prima == .dopo, nuova?.scelta != .dopo { dopo.removeAll { $0 == id } }
        scelte[id] = nuova
        if nuova?.scelta == .elimina, prima != .elimina { cestino.append(id) }
        if nuova?.scelta == .dopo, prima != .dopo { dopo.append(id) }
    }

    private func scrivi(_ ids: [String]) {
        let righe = ids.map { riga($0, scelte[$0]) }
        try? registro.aggiungi(righe)
        righeSuDisco += righe.count
    }

    private func riga(_ id: String, _ d: Decisione?) -> Data {
        var s = Scrittore()
        s.intero((d?.scelta ?? .nessuna).rawValue)
        s.reale(d?.quando.timeIntervalSince1970 ?? 0)
        s.testo(id)
        return s.dati
    }

    private func compatta() {
        // Prima gli elementi in attesa, nel loro ordine, poi gli altri.
        let inAttesa = cestino + dopo
        let insieme = Set(inAttesa)
        let ordine = inAttesa + scelte.keys.filter { !insieme.contains($0) }
        guard (try? registro.riscrivi(ordine.map { riga($0, scelte[$0]) })) != nil else { return }
        righeSuDisco = scelte.count
    }
}
