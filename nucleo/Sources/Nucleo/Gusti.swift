import Foundation

/// Impara che cosa elimini di solito. Due esperti insieme: una regressione logistica sulle caratteristiche
/// della foto e un voto delle foto più somiglianti già decise. Prima di parlare si mette alla prova sulle
/// scelte più recenti, che non ha usato per imparare: se sbaglia più di una volta su dieci resta zitto.
public struct Gusti: Sendable {
    public struct Esempio: Sendable {
        public var voce: Voce
        public var analisi: Analisi?
        public var eliminata: Bool
        public var quando: Date
        /// Scarto di un gruppo di scatti simili: insegna poco sul soggetto, quindi non conta fra i vicini.
        public var scarto: Bool
        public init(voce: Voce, analisi: Analisi?, eliminata: Bool, quando: Date, scarto: Bool = false) {
            self.voce = voce; self.analisi = analisi; self.eliminata = eliminata; self.quando = quando; self.scarto = scarto
        }
    }

    public static let esempiMinimi = 80
    public static let precisioneMinima = 0.9

    /// Quota di suggerimenti giusti nella prova, sulle scelte mai viste.
    public let precisione: Double
    public let provate: Int
    private let pesi: [Double]
    public let soglia: Double
    private let memoria: [(v: Impronta, eliminata: Bool)]

    /// Restituisce nil finché non è abbastanza affidabile.
    public init?(_ tutti: [Esempio], adesso: Date = Date()) {
        let esempi = tutti.sorted { $0.quando < $1.quando }.suffix(4_000)
        let eliminate = esempi.filter(\.eliminata).count
        guard esempi.count >= Self.esempiMinimi, eliminate >= 20, esempi.count - eliminate >= 20 else { return nil }

        let taglio = esempi.count * 3 / 4
        let scuola = Array(esempi.prefix(taglio)), esame = Array(esempi.suffix(esempi.count - taglio))
        let memoriaScuola = Self.memoria(scuola)
        let pesiScuola = Self.allena(scuola, memoriaScuola, adesso)
        let voti = esame.map { e in (p: Self.valuta(e.voce, e.analisi, pesiScuola, memoriaScuola, adesso, salta: nil), vera: e.eliminata) }
            .sorted { $0.p > $1.p }

        // La soglia più bassa che nella prova tiene la precisione richiesta, con un margine per i campioni piccoli.
        var migliore: (soglia: Double, precisione: Double, n: Int)?
        var giuste = 0
        for (i, x) in voti.enumerated() {
            if x.vera { giuste += 1 }
            let n = i + 1
            guard x.p >= 0.6, n >= 6 else { continue }
            if i + 1 < voti.count, voti[i + 1].p == x.p { continue }
            if Self.limiteInferiore(giuste, n) >= Self.precisioneMinima - 0.12, Double(giuste) / Double(n) >= Self.precisioneMinima {
                migliore = (x.p, Double(giuste) / Double(n), n)
            }
        }
        guard let m = migliore else { return nil }
        let intera = Array(esempi)
        memoria = Self.memoria(intera)
        pesi = Self.allena(intera, memoria, adesso)
        soglia = m.soglia; precisione = m.precisione; provate = m.n
        self.adesso = adesso
    }

    private let adesso: Date

    /// Probabilità che tu la elimini.
    public func probabilita(_ v: Voce, _ a: Analisi?) -> Double { Self.valuta(v, a, pesi, memoria, adesso, salta: nil) }

    /// Elementi non ancora decisi che quasi certamente elimineresti, dal più sicuro.
    public func proposte(_ voci: [Voce], _ analisi: [String: Analisi], massimo: Int = 300) -> [String] {
        voci.lazy.filter { !$0.protetta }
            .map { ($0.id, probabilita($0, analisi[$0.id])) }
            .filter { $0.1 >= soglia }
            .sorted { ($0.1, $0.0) > ($1.1, $1.0) }
            .prefix(massimo).map(\.0)
    }

    /// Le probabilità di tutte le voci. Costa: si calcola quando cambia quello che si è imparato, non a ogni scelta.
    public func previsioni(_ voci: [Voce], _ analisi: [String: Analisi]) -> [String: Double] {
        Dictionary(voci.lazy.filter { !$0.protetta }.map { ($0.id, probabilita($0, analisi[$0.id])) }, uniquingKeysWith: { a, _ in a })
    }

    // MARK: Interni

    /// Limite inferiore di Wilson all'80%: 6 su 6 non vale quanto 60 su 60.
    static func limiteInferiore(_ k: Int, _ n: Int) -> Double {
        guard n > 0 else { return 0 }
        let z = 0.84, p = Double(k) / Double(n), m = Double(n)
        return (p + z * z / (2 * m) - z * ((p * (1 - p) + z * z / (4 * m)) / m).squareRoot()) / (1 + z * z / m)
    }

    private static func memoria(_ e: [Esempio]) -> [(v: Impronta, eliminata: Bool)] {
        e.suffix(2_500).compactMap { x in x.scarto ? nil : x.analisi?.impronta.map { ($0, x.eliminata) } }
    }

    private static func tratti(_ v: Voce, _ a: Analisi?, _ vicini: Double, _ adesso: Date) -> [Double] {
        let t = v.tratti
        let anni = v.data.map { min(8, max(0, adesso.timeIntervalSince($0) / 31_557_600)) } ?? 3
        func si(_ x: Voce.Tratti) -> Double { t.contains(x) ? 1 : 0 }
        return [
            1, si(.screenshot), si(.registrazioneSchermo), si(.video), si(.live), si(.selfie), si(.ricevuta), si(.preferita), si(.modificata),
            v.latitudine == nil ? 0 : 1, anni / 4,
            v.video ? min(3, log1p(v.durata) / 2) : 0, min(3, log1p(Double(v.peso) / 1_000_000) / 2),
            Double(a?.estetica ?? 0) * 2, Double(a?.nitidezza ?? 0.6) * 2, a?.servizio == true ? 1 : 0,
            Double(min(a?.volti ?? 0, 4)) / 2, Double(a?.qualitaVolti ?? 0) * 2, a?.difetto == nil ? 0 : 1,
            vicini * 3,
        ]
    }

    /// Da -1 (le simili le tieni sempre) a 1 (le elimini sempre).
    private static func vicini(_ i: Impronta?, _ memoria: [(v: Impronta, eliminata: Bool)], salta: Int?) -> Double {
        guard let i, memoria.count >= 20 else { return 0 }
        var top: [(s: Float, e: Bool)] = []
        for (k, m) in memoria.enumerated() where k != salta {
            let s = i.somiglianza(m.v)
            guard s > 0.45 else { continue }
            if top.count < 9 { top.append((s, m.eliminata)); top.sort { $0.s > $1.s } }
            else if s > top[8].s { top[8] = (s, m.eliminata); top.sort { $0.s > $1.s } }
        }
        guard !top.isEmpty else { return 0 }
        let voto = top.reduce(0.0) { $0 + Double($1.s * $1.s) * ($1.e ? 1 : -1) }
        return voto / (top.reduce(0.0) { $0 + Double($1.s * $1.s) } + 1)
    }

    private static func valuta(_ v: Voce, _ a: Analisi?, _ w: [Double], _ m: [(v: Impronta, eliminata: Bool)], _ adesso: Date, salta: Int?) -> Double {
        let x = tratti(v, a, vicini(a?.impronta, m, salta: salta), adesso)
        return 1 / (1 + exp(-zip(x, w).reduce(0) { $0 + $1.0 * $1.1 }))
    }

    private static func allena(_ e: [Esempio], _ m: [(v: Impronta, eliminata: Bool)], _ adesso: Date) -> [Double] {
        // Ogni esempio non può votare per se stesso: si salta la sua posizione nella memoria.
        let inizio = max(0, e.count - 2_500)
        var posizione = 0
        let righe: [(x: [Double], y: Double)] = e.enumerated().map { i, x in
            var salta: Int?
            if i >= inizio, !x.scarto, x.analisi?.impronta != nil { salta = posizione; posizione += 1 }
            return (tratti(x.voce, x.analisi, vicini(x.analisi?.impronta, m, salta: salta), adesso), x.eliminata ? 1 : 0)
        }
        let d = righe[0].x.count, n = Double(righe.count)
        var w = [Double](repeating: 0, count: d), g2 = [Double](repeating: 1e-6, count: d)
        for _ in 0..<250 {
            var g = [Double](repeating: 0, count: d)
            for r in righe {
                var z = 0.0
                for k in 0..<d { z += w[k] * r.x[k] }
                let errore = 1 / (1 + exp(-z)) - r.y
                for k in 0..<d { g[k] += errore * r.x[k] }
            }
            for k in 0..<d {
                let passo = g[k] / n + (k == 0 ? 0 : 0.01 * w[k])
                g2[k] += passo * passo
                w[k] -= 0.3 * passo / g2[k].squareRoot()
            }
        }
        return w
    }
}
