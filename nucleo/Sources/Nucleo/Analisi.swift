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
    /// Riguardata a risoluzione più alta perché fa parte di un gruppo: occhi e nitidezza sono più affidabili.
    public var raffinata = false
    /// Nitidezza del soggetto misurata sulla foto grande: si confronta solo fra foto raffinate.
    public var nitidezzaSoggetto: Float = 0

    public init(modifica: Date) { self.modifica = modifica }

    public func accoda(a s: inout Scrittore) { scrivi(&s) }
    public static func leggi(_ l: inout Lettore) -> Analisi? { Analisi(&l) }

    func scrivi(_ s: inout Scrittore) {
        s.intero(Self.versione)
        s.reale(modifica.timeIntervalSince1970)
        s.intero(firma)
        for f in [nitidezza, luce, neri, bianchi, contrasto, estetica, qualitaVolti, occhi, centroX, centroY, nitidezzaSoggetto] { s.reale(f) }
        s.intero(UInt8((servizio ? 1 : 0) | (approssimata ? 2 : 0) | (raffinata ? 4 : 0)))
        s.intero(UInt8(min(volti, 255)))
        s.byte(impronta?.v ?? [])
    }

    init?(_ l: inout Lettore) {
        guard l.intero(UInt8.self) == Self.versione, let m = l.double(), let f = l.intero(UInt64.self) else { return nil }
        self.init(modifica: Date(timeIntervalSince1970: m))
        firma = f
        var r: [Float] = []
        for _ in 0..<11 { guard let x = l.float() else { return nil }; r.append(x) }
        (nitidezza, luce, neri, bianchi, contrasto) = (r[0], r[1], r[2], r[3], r[4])
        (estetica, qualitaVolti, occhi, centroX, centroY) = (r[5], r[6], r[7], r[8], r[9])
        nitidezzaSoggetto = r[10]
        guard let b = l.intero(UInt8.self), let n = l.intero(UInt8.self), let v = l.byte() else { return nil }
        servizio = b & 1 != 0; approssimata = b & 2 != 0; raffinata = b & 4 != 0; volti = Int(n)
        impronta = Impronta(v: v)
    }

    public enum Difetto: String, Sendable, CaseIterable {
        case sfocata = "Sfocata", buia = "Troppo buia", bruciata = "Troppo chiara", vuota = "Senza soggetto"
    }

    /// Difetti evidenti e basta: nel dubbio una foto è buona.
    public var difetto: Difetto? {
        if approssimata { return nil }
        if neri > 0.82, luce < 0.05 { return .buia }
        if bianchi > 0.75 { return .bruciata }
        if contrasto < 0.07 { return .vuota }
        // Vision può apprezzare uno sfocato voluto: serve l'accordo di entrambi i giudizi.
        if nitidezza < 0.10, estetica < 0.15, qualitaVolti < 0.45 { return .sfocata }
        return nil
    }
}

public struct Peso: Sendable, Equatable {
    public var byte: Int64
    /// Parte occupata dal filmato di una Live Photo: è lo spazio che si recupera tenendo solo la foto.
    public var movimento: Int64
    /// Il nome del file non è quello della fotocamera: arriva da una chat, dal web o da un'altra app.
    public var ricevuta: Bool
    public init(byte: Int64, movimento: Int64 = 0, ricevuta: Bool = false) { self.byte = byte; self.movimento = movimento; self.ricevuta = ricevuta }

    /// Fotocamera, screenshot e registrazioni hanno nomi riconoscibili; WhatsApp, Telegram e il web no.
    public static func daFuori(nome: String) -> Bool {
        let n = (nome as NSString).deletingPathExtension.uppercased()
        if n.range(of: #"^(IMG|MOV|RPREPLAY|VID|DSC|DSCF|DSCN|P|PXL|GOPR|GH|GX|DJI|SAM|PANO|BURST|SCREEN)[_0-9A-Z ]*\d{3,}"#, options: .regularExpression) != nil {
            // Android e WhatsApp per Android: IMG-20260812-WA0003.
            return n.range(of: #"-WA\d+$"#, options: .regularExpression) != nil
        }
        if n.range(of: #"^\d{8}_\d{6}"#, options: .regularExpression) != nil { return false }
        if n.range(of: #"-WA\d+$|WHATSAPP|TELEGRAM|INSTAGRAM|FB_IMG|SNAPCHAT|TIKTOK|MESSENGER|PINTEREST"#, options: .regularExpression) != nil { return true }
        // WhatsApp e Telegram su iPhone salvano con un identificatore: 8 cifre, trattino, 4 cifre e così via.
        return n.range(of: #"^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}"#, options: .regularExpression) != nil
    }
}

/// Pesi misurati, analisi e impronte dei file, conservati in un registro.
public final class ArchivioAnalisi {
    public private(set) var analisi: [String: Analisi] = [:]
    public private(set) var pesi: [String: Peso] = [:]
    /// SHA-256 dell'originale, solo per gli elementi con lo stesso peso di un altro.
    public private(set) var impronteFile: [String: String] = [:]
    /// Argomenti e testo letti nelle immagini, per la ricerca e per gli screenshot.
    public private(set) var contenuti: [String: Contenuto] = [:]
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
            case 2: if let b = l.intero(Int64.self), let m = l.intero(Int64.self), let r = l.intero(UInt8.self) { pesi[id] = Peso(byte: b, movimento: m, ricevuta: r != 0) }
            case 3: analisi[id] = nil; pesi[id] = nil; impronteFile[id] = nil; contenuti[id] = nil
            case 4: if let h = l.testo() { impronteFile[id] = h }
            case 5: if let c = Contenuto(&l) { contenuti[id] = c }
            default: break
            }
        }
        if righe > 4_000, righe > (analisi.count + pesi.count + impronteFile.count + contenuti.count) * 2 { compatta() }
    }

    public func salva(_ nuove: [(String, Analisi)]) {
        for (id, a) in nuove { analisi[id] = a }
        scrivi(nuove.map { rigaAnalisi($0.0, $0.1) })
    }

    public func salvaPesi(_ nuovi: [(String, Peso)]) {
        for (id, b) in nuovi { pesi[id] = b }
        scrivi(nuovi.map { rigaPeso($0.0, $0.1) })
    }

    public func salvaImpronteFile(_ nuove: [(String, String)]) {
        for (id, h) in nuove { impronteFile[id] = h }
        scrivi(nuove.map { rigaFile($0.0, $0.1) })
    }

    public func salva(contenuti nuovi: [(String, Contenuto)]) {
        for (id, c) in nuovi { contenuti[id] = c }
        scrivi(nuovi.map { rigaContenuto($0.0, $0.1) })
    }

    /// Una foto ritoccata dopo l'analisi cambia peso, contenuto e file.
    public func dimentica(_ ids: Set<String>) {
        let presenti = ids.filter { analisi[$0] != nil || pesi[$0] != nil || impronteFile[$0] != nil || contenuti[$0] != nil }
        for id in presenti { analisi[id] = nil; pesi[id] = nil; impronteFile[id] = nil; contenuti[id] = nil }
        scrivi(presenti.map { var s = Scrittore(); s.intero(UInt8(3)); s.testo($0); return s.dati })
    }

    private func scrivi(_ r: [Data]) { try? registro.aggiungi(r); righe += r.count }
    private func rigaAnalisi(_ id: String, _ a: Analisi) -> Data { var s = Scrittore(); s.intero(UInt8(1)); s.testo(id); a.scrivi(&s); return s.dati }
    private func rigaPeso(_ id: String, _ p: Peso) -> Data {
        var s = Scrittore(); s.intero(UInt8(2)); s.testo(id); s.intero(p.byte); s.intero(p.movimento); s.intero(UInt8(p.ricevuta ? 1 : 0)); return s.dati
    }
    private func rigaFile(_ id: String, _ h: String) -> Data { var s = Scrittore(); s.intero(UInt8(4)); s.testo(id); s.testo(h); return s.dati }
    private func rigaContenuto(_ id: String, _ c: Contenuto) -> Data { var s = Scrittore(); s.intero(UInt8(5)); s.testo(id); c.scrivi(&s); return s.dati }
    private func compatta() {
        let tutte = analisi.map { rigaAnalisi($0.key, $0.value) } + pesi.map { rigaPeso($0.key, $0.value) } + impronteFile.map { rigaFile($0.key, $0.value) } + contenuti.map { rigaContenuto($0.key, $0.value) }
        if (try? registro.riscrivi(tutte)) != nil { righe = tutte.count }
    }
}
