import Foundation

/// La strada più corta per liberare spazio: mette in fila le scelte che rendono di più per ogni secondo di attenzione
/// e cambia idea mentre decidi. Se tieni tre video di fila, i video scendono e sale qualcos'altro.
public struct Piano: Sendable, Equatable {
    public enum Tipo: Int, CaseIterable, Sendable {
        case copie, simili, video, registrazione, scaduto, screenshot, difettosa, ricevuta, documento, abitudine

        /// Quanto spesso ci si aspetta che venga eliminato, prima di aver visto le tue scelte.
        var fiducia: Double {
            switch self {
            case .copie: 0.97; case .simili: 0.75; case .video: 0.35; case .registrazione: 0.7; case .scaduto: 0.92
            case .screenshot: 0.55; case .difettosa: 0.85; case .ricevuta: 0.5; case .documento: 0.4; case .abitudine: 0.9
            }
        }
        /// Tempo tipico per decidere.
        var secondi: Double {
            switch self {
            case .copie: 2; case .simili: 5; case .video: 6; case .registrazione: 4; case .screenshot, .scaduto, .difettosa, .abitudine: 1.5; case .ricevuta, .documento: 2
            }
        }
    }

    public struct Passo: Identifiable, Sendable, Equatable {
        public var id: String { voci[0] }
        public var tipo: Tipo
        public var voci: [String]
        /// Presente quando si sceglie quale tenere.
        public var gruppo: Gruppo?
        /// Quello che si libera eliminando ciò che è di troppo.
        public var byte: Int64
        var fiducia: Double
    }

    public struct Stima: Sendable, Equatable {
        public var scelte: Int
        public var secondi: Double
        public var minuti: Int { max(1, Int((secondi / 60).rounded(.up))) }
    }

    public private(set) var passi: [Passo] = []
    private var tolti: [Tipo: Double] = [:]
    private var visti: [Tipo: Double] = [:]

    public init() {}

    public init(_ i: Inventario, voce: (String) -> Voce?, scelta: (String) -> Scelta, scaduto: (String) -> Bool, abitudine: ((Voce) -> Double)? = nil) {
        var usate = Set<String>()
        for (tipo, gruppi) in [(Tipo.copie, i.copie), (.simili, i.simili)] {
            for g in gruppi where g.voci.allSatisfy({ !usate.contains($0) }) {
                let via = g.superflue(voce)
                guard !via.isEmpty else { continue }
                usate.formUnion(g.voci)
                passi.append(Passo(tipo: tipo, voci: g.voci, gruppo: g, byte: via.reduce(0) { $0 + (voce($1)?.peso ?? 0) }, fiducia: tipo.fiducia))
            }
        }
        let resto: [(Tipo, Categoria)] = [(.video, .video), (.registrazione, .registrazioni), (.screenshot, .screenshot), (.difettosa, .difettose), (.abitudine, .proposte), (.ricevuta, .ricevute), (.documento, .servizio)]
        for (tipo, c) in resto {
            for id in i[c].voci {
                guard let v = voce(id), !v.protetta, scelta(id) == .nessuna, usate.insert(id).inserted else { continue }
                let t = tipo == .screenshot && scaduto(id) ? Tipo.scaduto : tipo
                // Le tue abitudini contano quanto l'esperienza generale.
                let f = abitudine.map { ($0(v) + t.fiducia) / 2 } ?? t.fiducia
                passi.append(Passo(tipo: t, voci: [id], gruppo: nil, byte: v.peso, fiducia: f))
            }
        }
        passi = ordina(passi, mancano: .max)
    }

    /// Probabilità aggiornata con quello che hai fatto finora in questa sessione.
    func probabilita(_ p: Passo) -> Double {
        let forza = 3.0
        return (p.fiducia * forza + (tolti[p.tipo] ?? 0)) / (forza + (visti[p.tipo] ?? 0))
    }

    private func atteso(_ p: Passo) -> Double { probabilita(p) * Double(p.byte) }
    private func resa(_ p: Passo) -> Double { atteso(p) / p.tipo.secondi }

    /// Quello che si libera eliminando tutto ciò che è di troppo: una somma di pesi veri, mai una previsione.
    public var massimo: Int64 { passi.reduce(0) { $0 + $1.byte } }
    /// Quello che ci si aspetta davvero, contando che qualcosa si tiene. Serve a scegliere i traguardi, non si mostra.
    private var previsto: Double { passi.reduce(0) { $0 + atteso($1) } }

    public func stima(_ obiettivo: Int64) -> Stima {
        var s = Stima(scelte: 0, secondi: 0), somma = 0.0
        for p in passi {
            if somma >= Double(obiettivo) { break }
            somma += atteso(p); s.scelte += 1; s.secondi += p.tipo.secondi
        }
        return s
    }

    /// Fino a tre traguardi tondi che si possono raggiungere davvero.
    public var traguardi: [Int64] {
        let tondi: [Int64] = [25, 50, 100, 250, 500, 1_000, 2_000, 5_000, 10_000, 20_000, 50_000, 100_000].map { $0 * 1_000_000 }
        return Array(tondi.filter { Double($0) <= previsto * 0.92 }.suffix(3))
    }

    /// Dopo una scelta: `quota` è la parte eliminata, da 0 a 1.
    public mutating func registra(_ p: Passo, quota: Double) {
        visti[p.tipo, default: 0] += 1
        tolti[p.tipo, default: 0] += min(1, max(0, quota))
    }

    /// Prima ciò che rende di più. Dentro la parte che basta per arrivare al traguardo le scelte dello stesso tipo stanno vicine:
    /// passare di continuo da un video a uno scontrino stanca.
    public func ordina(_ p: [Passo], mancano: Int64) -> [Passo] {
        let r = p.map { (p: $0, resa: resa($0)) }.sorted { ($0.resa, $1.p.id) > ($1.resa, $0.p.id) }.map(\.p)
        guard mancano < .max else { return r }
        var somma = 0.0, n = 0
        while n < r.count, somma < Double(mancano) * 1.15 { somma += atteso(r[n]); n += 1 }
        let vicine = Dictionary(grouping: r.prefix(n), by: \.tipo).values
            .sorted { a, b in (a.reduce(0) { $0 + atteso($1) }, b[0].id) > (b.reduce(0) { $0 + atteso($1) }, a[0].id) }.flatMap { $0 }
        return vicine + r.dropFirst(n)
    }
}
