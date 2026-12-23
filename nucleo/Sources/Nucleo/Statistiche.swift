import Foundation

/// Totali di sempre: quanto hai rivisto e quanto spazio hai recuperato.
public struct Totali: Codable, Equatable, Sendable {
    public var viste = 0
    public var foto = 0
    public var video = 0
    public var byte: Int64 = 0
    public var compressi: Int64 = 0
    public init() {}
    public var liberati: Int64 { byte + compressi }
}

/// I numeri di un anno di foto.
public struct Annata: Sendable, Equatable {
    public var anno: Int
    public var foto = 0, video = 0, selfie = 0, screenshot = 0, preferite = 0
    public var secondiVideo: Double = 0
    public var byte: Int64 = 0
    /// Foto per mese, da gennaio a dicembre.
    public var mesi = [Int](repeating: 0, count: 12)
    /// Foto per ora del giorno.
    public var ore = [Int](repeating: 0, count: 24)
    public var giornoPieno: (data: Date, quante: Int)?
    public var serieGiorni = 0
    public var luoghi = 0
    public var luogoPrincipale: (latitudine: Double, longitudine: Double, quante: Int)?
    /// Le foto più riuscite, diverse fra loro.
    public var migliori: [String] = []

    public static func == (a: Annata, b: Annata) -> Bool { a.anno == b.anno && a.foto == b.foto && a.video == b.video && a.byte == b.byte && a.migliori == b.migliori }

    public init?(anno: Int, voci tutte: [Voce], analisi: [String: Analisi], calendario c: Calendar) {
        let voci = tutte.filter { $0.data.map { c.component(.year, from: $0) == anno } ?? false }
        guard !voci.isEmpty else { return nil }
        self.anno = anno
        var giorni: [Date: Int] = [:]
        for v in voci {
            let d = v.data!
            if v.video { video += 1; secondiVideo += v.durata } else { foto += 1 }
            if v.tratti.contains(.selfie) { selfie += 1 }
            if v.tratti.contains(.screenshot) { screenshot += 1 }
            if v.preferita { preferite += 1 }
            byte += v.peso
            // Gli screenshot non sono momenti della giornata.
            if v.tratti.isDisjoint(with: [.screenshot, .registrazioneSchermo, .ricevuta]) {
                mesi[c.component(.month, from: d) - 1] += 1
                ore[c.component(.hour, from: d)] += 1
                giorni[c.startOfDay(for: d), default: 0] += 1
            }
        }
        if let g = giorni.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) { giornoPieno = (g.key, g.value) }
        var serie = 0; var prima: Date?
        for g in giorni.keys.sorted() {
            serie = prima.flatMap { c.date(byAdding: .day, value: 1, to: $0) } == g ? serie + 1 : 1
            serieGiorni = max(serieGiorni, serie); prima = g
        }
        let posti = Luoghi.raggruppa(voci, gradi: 0.25)
        luoghi = posti.count
        if let p = posti.max(by: { $0.voci.count < $1.voci.count }) { luogoPrincipale = (p.latitudine, p.longitudine, p.voci.count) }
        migliori = Montaggio.scegli(voci.filter { !$0.video }, analisi, quante: 9)
    }

    public var meseTop: Int? { mesi.max()! > 0 ? mesi.firstIndex(of: mesi.max()!)! + 1 : nil }
    public var oraTop: Int? { ore.max()! > 0 ? ore.firstIndex(of: ore.max()!)! : nil }
}

public struct Luogo: Identifiable, Sendable, Equatable {
    public var id: String
    public var latitudine: Double, longitudine: Double
    /// Dalla più recente.
    public var voci: [String]
    public var copertina: String
}

public enum Luoghi {
    /// Raggruppa per celle di una griglia larga `gradi` e fonde le celle confinanti troppo vicine,
    /// così due gruppi non si sovrappongono sulla mappa.
    public static func raggruppa(_ voci: [Voce], gradi: Double, analisi: [String: Analisi] = [:]) -> [Luogo] {
        struct Cella: Hashable { var x: Int, y: Int }
        struct Somma { var la = 0.0, lo = 0.0; var v: [Voce] = [] }
        let g = max(gradi, 1e-5)
        var celle: [Cella: Somma] = [:]
        for v in voci {
            guard let la = v.latitudine, let lo = v.longitudine, abs(la) <= 90, abs(lo) <= 180, !(la == 0 && lo == 0) else { continue }
            let k = Cella(x: Int((lo / g).rounded(.down)), y: Int((la / g).rounded(.down)))
            celle[k, default: Somma()].la += la; celle[k]!.lo += lo; celle[k]!.v.append(v)
        }
        var gruppi = celle.sorted { ($0.value.v.count, $1.key.x, $1.key.y) > ($1.value.v.count, $0.key.x, $0.key.y) }.map(\.value)
        var esito: [Somma] = []
        while !gruppi.isEmpty {
            var s = gruppi.removeFirst()
            let (cla, clo) = (s.la / Double(s.v.count), s.lo / Double(s.v.count))
            gruppi.removeAll { x in
                let (la, lo) = (x.la / Double(x.v.count), x.lo / Double(x.v.count))
                guard abs(la - cla) < g * 0.6, abs(lo - clo) < g * 0.6 else { return false }
                s.la += x.la; s.lo += x.lo; s.v += x.v
                return true
            }
            esito.append(s)
        }
        return esito.map { s in
            let v = s.v.sorted { ($0.data ?? .distantPast, $0.id) > ($1.data ?? .distantPast, $1.id) }
            return Luogo(id: v.last!.id, latitudine: s.la / Double(v.count), longitudine: s.lo / Double(v.count), voci: v.map(\.id),
                         copertina: Raccolte.copertina(v, analisi) ?? v[0].id)
        }
    }
}
