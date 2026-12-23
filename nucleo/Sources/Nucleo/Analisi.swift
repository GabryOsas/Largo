import Foundation

/// Quello che l'app ha capito guardando una foto. Si calcola una volta e si conserva.
public struct Analisi: Sendable, Equatable {
    public static let versione: UInt8 = 1
    /// Se la foto viene modificata dopo, l'analisi va rifatta.
    public var modifica: Date
    public var impronta: Impronta?
    public var firma: UInt64 = 0
    public var nitidezza: Float = 1
    public var luce: Float = 0.5
    public var neri: Float = 0
    public var bianchi: Float = 0
    public var contrasto: Float = 0.5
    /// Giudizio estetico di Vision, da -1 a 1.
    public var estetica: Float = 0
    /// Scontrini, documenti, lavagne: utili ma non ricordi.
    public var servizio = false
    public var volti: Int = 0
    /// Media della qualità dei volti, 0...1.
    public var qualitaVolti: Float = 0
    /// Il volto con gli occhi più chiusi: 0 chiusi, 1 aperti. In una foto di gruppo basta uno a rovinarla.
    public var occhi: Float = 1
    /// Centro d'interesse, 0...1 dall'alto a sinistra: serve per ritagliare bene le copertine.
    public var centroX: Float = 0.5
    public var centroY: Float = 0.5
    /// La miniatura era troppo piccola per giudicare la nitidezza (originale solo su iCloud).
    public var approssimata = false

    public init(modifica: Date) { self.modifica = modifica }

    func scrivi(_ s: inout Scrittore) {
        s.intero(Self.versione)
        s.reale(modifica.timeIntervalSince1970)
        s.intero(firma)
        for f in [nitidezza, luce, neri, bianchi, contrasto, estetica, qualitaVolti, occhi, centroX, centroY] { s.reale(f) }
        s.intero(UInt8((servizio ? 1 : 0) | (approssimata ? 2 : 0)))
        s.intero(UInt8(min(volti, 255)))
        s.byte(impronta?.v ?? [])
    }

    init?(_ l: inout Lettore) {
        guard l.intero(UInt8.self) == Self.versione, let m = l.double(), let f = l.intero(UInt64.self) else { return nil }
        self.init(modifica: Date(timeIntervalSince1970: m))
        firma = f
        var r: [Float] = []
        for _ in 0..<10 { guard let x = l.float() else { return nil }; r.append(x) }
        (nitidezza, luce, neri, bianchi, contrasto) = (r[0], r[1], r[2], r[3], r[4])
        (estetica, qualitaVolti, occhi, centroX, centroY) = (r[5], r[6], r[7], r[8], r[9])
        guard let b = l.intero(UInt8.self), let n = l.intero(UInt8.self), let v = l.byte() else { return nil }
        servizio = b & 1 != 0; approssimata = b & 2 != 0; volti = Int(n)
        impronta = Impronta(v: v)
    }

    public enum Difetto: String, Sendable, CaseIterable {
        case sfocata = "Sfocata", buia = "Troppo buia", bruciata = "Troppo chiara", vuota = "Senza soggetto"
    }

    /// Difetti evidenti e basta: nel dubbio una foto è buona.
    public var difetto: Difetto? {
        if approssimata { return nil }
        if contrasto < 0.07 { return .vuota }
        if neri > 0.82, luce < 0.05 { return .buia }
        if bianchi > 0.75 { return .bruciata }
        // Vision può apprezzare uno sfocato voluto: serve l'accordo di entrambi i giudizi.
        if nitidezza < 0.10, estetica < 0.15, qualitaVolti < 0.45 { return .sfocata }
        return nil
    }
}

/// Pesi misurati e analisi, conservati in un registro.
public final class ArchivioAnalisi {
    public private(set) var analisi: [String: Analisi] = [:]
    public private(set) var pesi: [String: Int64] = [:]
    private let registro: Registro
    private var righe = 0

    public init(url: URL) {
        registro = Registro(url: url)
        for riga in registro.leggi() {
            righe += 1
            var l = Lettore(riga)
            guard let tipo = l.intero(UInt8.self), let id = l.testo() else { continue }
            switch tipo {
            case 1: if let a = Analisi(&l) { analisi[id] = a }
            case 2: if let b = l.intero(Int64.self) { pesi[id] = b }
            case 3: analisi[id] = nil; pesi[id] = nil
            default: break
            }
        }
        if righe > 4_000, righe > (analisi.count + pesi.count) * 2 { compatta() }
    }

    public func salva(_ nuove: [(String, Analisi)]) {
        for (id, a) in nuove { analisi[id] = a }
        scrivi(nuove.map { rigaAnalisi($0.0, $0.1) })
    }

    public func salvaPesi(_ nuovi: [(String, Int64)]) {
        for (id, b) in nuovi { pesi[id] = b }
        scrivi(nuovi.map { rigaPeso($0.0, $0.1) })
    }

    public func dimentica(_ ids: Set<String>) {
        let presenti = ids.filter { analisi[$0] != nil || pesi[$0] != nil }
        for id in presenti { analisi[id] = nil; pesi[id] = nil }
        scrivi(presenti.map { var s = Scrittore(); s.intero(UInt8(3)); s.testo($0); return s.dati })
    }

    private func scrivi(_ r: [Data]) { try? registro.aggiungi(r); righe += r.count }
    private func rigaAnalisi(_ id: String, _ a: Analisi) -> Data { var s = Scrittore(); s.intero(UInt8(1)); s.testo(id); a.scrivi(&s); return s.dati }
    private func rigaPeso(_ id: String, _ b: Int64) -> Data { var s = Scrittore(); s.intero(UInt8(2)); s.testo(id); s.intero(b); return s.dati }
    private func compatta() {
        let tutte = analisi.map { rigaAnalisi($0.key, $0.value) } + pesi.map { rigaPeso($0.key, $0.value) }
        if (try? registro.riscrivi(tutte)) != nil { righe = tutte.count }
    }
}
