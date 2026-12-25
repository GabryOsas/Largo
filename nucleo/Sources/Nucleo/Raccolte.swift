import Foundation

public struct Mese: Hashable, Comparable, Codable, Sendable, Identifiable {
    public var anno: Int, mese: Int
    public init(anno: Int, mese: Int) { self.anno = anno; self.mese = mese }
    public var id: String { "\(anno)-\(mese)" }
    public static func < (a: Mese, b: Mese) -> Bool { (a.anno, a.mese) < (b.anno, b.mese) }
}

public struct Fascia: Identifiable, Sendable, Equatable {
    public var id: String { mese.id }
    public var mese: Mese
    /// Dalla più vecchia alla più recente.
    public var voci: [String]
    public var byte: Int64
    /// Falso se anche un solo peso è stimato.
    public var pesoEsatto: Bool
    public var decise: Int
    public var copertina: String?
    public var finita: Bool { decise >= voci.count }
    public var avanzamento: Double { voci.isEmpty ? 1 : Double(decise) / Double(voci.count) }
}

public enum Raccolte {
    public static func fasce(_ voci: [Voce], scelte: (String) -> Scelta, analisi: [String: Analisi], calendario: Calendar) -> [Fascia] {
        var mesi: [Mese: [Voce]] = [:]
        for v in voci {
            guard let d = v.data else { continue }
            let c = calendario.dateComponents([.year, .month], from: d)
            mesi[Mese(anno: c.year ?? 0, mese: c.month ?? 0), default: []].append(v)
        }
        return mesi.map { m, v in
            let ordinate = v.sorted { ($0.data!, $0.id) < ($1.data!, $1.id) }
            return Fascia(mese: m, voci: ordinate.map(\.id), byte: v.reduce(0) { $0 + $1.peso }, pesoEsatto: v.allSatisfy { $0.byte != nil },
                          decise: v.filter { let s = scelte($0.id); return s == .tieni || s == .elimina }.count,
                          copertina: copertina(ordinate, analisi))
        }.sorted { $0.mese > $1.mese }
    }

    /// La foto che rappresenta meglio un insieme: bella, nitida, orizzontale se possibile, mai uno screenshot.
    public static func copertina(_ voci: [Voce], _ analisi: [String: Analisi]) -> String? {
        func voto(_ v: Voce) -> Float {
            var s: Float = v.preferita ? 0.6 : 0
            if !v.tratti.isDisjoint(with: [.screenshot, .registrazioneSchermo]) { s -= 3 }
            if v.tratti.contains(.ricevuta) { s -= 0.3 }
            if v.larghezza > v.altezza { s += 0.15 }
            if let a = analisi[v.id] {
                s += a.estetica + 0.2 * a.nitidezza
                if a.servizio { s -= 2 }
                if a.difetto != nil { s -= 1 }
            } else { s -= 0.2 }
            return s
        }
        return voci.map { ($0.id, voto($0)) }.max { ($0.1, $1.0) < ($1.1, $0.0) }?.0
    }

    /// Foto dello stesso giorno negli anni passati, raggruppate per anno dal più recente.
    /// Il 29 febbraio, negli anni non bisestili, vale il 28.
    public static func inQuestoGiorno(_ voci: [Voce], oggi: Date, calendario: Calendar) -> [(anno: Int, voci: [Voce])] {
        let o = calendario.dateComponents([.year, .month, .day], from: oggi)
        var giorni = [(o.month!, o.day!)]
        if o.month == 2, o.day == 28, !calendario.bisestile(o.year!) { giorni.append((2, 29)) }
        var anni: [Int: [Voce]] = [:]
        for v in voci {
            guard let d = v.data else { continue }
            let c = calendario.dateComponents([.year, .month, .day], from: d)
            guard c.year! < o.year!, giorni.contains(where: { $0 == (c.month!, c.day!) }) else { continue }
            anni[c.year!, default: []].append(v)
        }
        return anni.sorted { $0.key > $1.key }.map { ($0.key, $0.value.sorted { ($0.data!, $0.id) < ($1.data!, $1.id) }) }
    }

    /// Giorni dell'anno (mese * 100 + giorno) in cui c'è almeno una foto di un anno passato.
    public static func giorniPieni(_ voci: [Voce], oggi: Date, calendario: Calendar) -> Set<Int> {
        let anno = calendario.component(.year, from: oggi)
        return Set(voci.compactMap { v -> Int? in
            guard let d = v.data else { return nil }
            let c = calendario.dateComponents([.year, .month, .day], from: d)
            return c.year! < anno ? c.month! * 100 + c.day! : nil
        })
    }

    /// Pesca foto mai decise da periodi diversi: prima si sorteggia il mese, poi la foto.
    /// Un sorteggio semplice mostrerebbe quasi solo i mesi con più scatti.
    public static func aCaso(_ voci: [Voce], quante: Int, scelte: (String) -> Scelta, calendario: Calendar, seme: UInt64) -> [String] {
        var caso = Caso(seme: seme)
        var mesi: [Int: [String]] = [:]
        for v in voci where scelte(v.id) == .nessuna {
            let c = v.data.map { calendario.dateComponents([.year, .month], from: $0) }
            mesi[(c?.year ?? 0) * 12 + (c?.month ?? 0), default: []].append(v.id)
        }
        var gruppi = mesi.sorted { $0.key < $1.key }.map { $0.value.sorted().shuffled(using: &caso) }
        var esito: [String] = []
        while esito.count < quante, !gruppi.isEmpty {
            // La radice quadrata tiene un po' conto della quantità senza farla dominare.
            let pesi = gruppi.map { Double($0.count).squareRoot() }
            var x = Double.random(in: 0..<pesi.reduce(0, +), using: &caso)
            var k = 0
            while k < pesi.count - 1, x >= pesi[k] { x -= pesi[k]; k += 1 }
            esito.append(gruppi[k].removeLast())
            if gruppi[k].isEmpty { gruppi.remove(at: k) }
        }
        return esito
    }
}

extension Calendar {
    func bisestile(_ anno: Int) -> Bool { anno % 4 == 0 && (anno % 100 != 0 || anno % 400 == 0) }
}

/// Serie di giorni consecutivi con "In questo giorno" completato. I giorni in cui non c'era niente da
/// vedere non la interrompono: non sarebbe colpa tua.
public struct Serie: Codable, Equatable, Sendable {
    public private(set) var giorni: Int = 0
    public private(set) var record: Int = 0
    public private(set) var ultimo: Date?
    public init() {}

    public func fattoOggi(_ oggi: Date, _ c: Calendar) -> Bool { ultimo.map { c.isDate($0, inSameDayAs: oggi) } ?? false }

    /// `vuoto` dice se in un certo giorno non c'erano foto da rivedere.
    public mutating func completa(_ oggi: Date, _ c: Calendar, vuoto: (Date) -> Bool = { _ in false }) {
        guard !fattoOggi(oggi, c) else { return }
        giorni = attiva(oggi, c, vuoto: vuoto) ? giorni + 1 : 1
        ultimo = c.startOfDay(for: oggi)
        record = max(record, giorni)
    }

    /// Il numero da mostrare: zero se la serie si è interrotta.
    public func attuale(_ oggi: Date, _ c: Calendar, vuoto: (Date) -> Bool = { _ in false }) -> Int {
        attiva(oggi, c, vuoto: vuoto) ? giorni : 0
    }

    private func attiva(_ oggi: Date, _ c: Calendar, vuoto: (Date) -> Bool) -> Bool {
        guard let ultimo else { return false }
        var g = c.date(byAdding: .day, value: 1, to: c.startOfDay(for: ultimo))!
        let fine = c.startOfDay(for: oggi)
        var passi = 0
        while g < fine {
            if !vuoto(g) { return false }
            g = c.date(byAdding: .day, value: 1, to: g)!
            passi += 1
            if passi > 60 { return false }
        }
        return true
    }
}
