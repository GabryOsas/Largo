import Foundation

/// Di che cosa parla uno screenshot e fino a quando serve, capito dal testo che c'è scritto.
/// Una data di scadenza c'è solo quando si può dire con certezza: nel dubbio non scade mai.
public struct Appunto: Sendable, Equatable {
    public enum Tipo: UInt8, CaseIterable, Sendable {
        case altro, codice, biglietto, spedizione, offerta, pagamento, accesso, percorso, conversazione, social
        public var titolo: String {
            switch self {
            case .altro: "Altri"; case .codice: "Codici usa e getta"; case .biglietto: "Biglietti e prenotazioni"; case .spedizione: "Spedizioni"; case .offerta: "Offerte"
            case .pagamento: "Pagamenti e ricevute"; case .accesso: "Password e accessi"; case .percorso: "Percorsi"; case .conversazione: "Conversazioni"; case .social: "Social"
            }
        }
    }

    public var tipo: Tipo
    /// Da questo momento non serve più.
    public var scadenza: Date?
    public init(_ tipo: Tipo, scadenza: Date? = nil) { self.tipo = tipo; self.scadenza = scadenza }

    public func scaduto(_ oggi: Date) -> Bool { scadenza.map { $0 < oggi } ?? false }

    private static let giorno = 86_400.0

    public static func capisci(_ testo: String, scattata: Date?, calendario: Calendar) -> Appunto {
        let t = Testo.liscio(testo), parole = Set(Testo.parole(t))
        func quante(_ voci: [String]) -> Int { voci.reduce(0) { $0 + (($1.contains(" ") || $1.contains("-") ? t.contains($1) : parole.contains($1)) ? 1 : 0) } }
        func dopo(_ g: Double) -> Date? { scattata.map { $0.addingTimeInterval(g * giorno) } }
        /// L'ultima data scritta, purché abbia senso rispetto a quando è stato fatto lo screenshot: niente date di nascita o di emissione.
        let ultima = Datario.trova(testo, riferimento: scattata, calendario: calendario).filter { d in scattata.map { d > $0.addingTimeInterval(-3 * giorno) && d < $0.addingTimeInterval(800 * giorno) } ?? true }.max()
        let importo = t.range(of: #"(€|\beur\b)\s?\d|\d\s?(€|eur\b|euro\b)"#, options: .regularExpression) != nil

        // Chiavi e password non si propongono mai, anche se assomigliano a un codice temporaneo.
        if quante(["password", "passkey", "wi-fi", "wifi", "nome utente", "chiave di recupero", "codice di recupero", "codici di recupero", "codici di backup", "recovery key", "recovery code", "backup codes", "seed phrase", "puk"]) > 0 { return Appunto(.accesso) }

        let sconto = quante(["sconto", "sconti", "coupon", "offerta", "offerte", "promo", "promozione", "voucher", "saldi", "valido fino", "valida fino", "discount"])
        let percento = t.range(of: #"\d\s?%"#, options: .regularExpression) != nil
        if sconto == 0, quante(["codice di verifica", "codice di sicurezza", "codice di conferma", "codice di accesso", "codice otp", "codice temporaneo", "il tuo codice", "otp", "verification code", "security code", "login code", "your code", "one-time", "usa e getta"]) > 0,
           t.range(of: #"\b\d{4,8}\b|\b\d{3}[ -]\d{3}\b"#, options: .regularExpression) != nil { return Appunto(.codice, scadenza: dopo(1)) }

        let viaggio = quante(["treno", "volo", "gate", "imbarco", "posto", "carrozza", "binario", "partenza", "biglietto", "biglietti", "prenotazione", "check-in", "pnr", "ingresso", "settore", "fila", "platea", "terminal", "passeggero", "boarding", "seat", "flight", "ticket", "booking", "appuntamento", "concerto", "spettacolo", "cinema", "sala", "hotel", "departure"])
        let paga = quante(["iban", "bonifico", "pagamento", "pagato", "totale", "ricevuta", "fattura", "scontrino", "importo", "saldo", "transazione", "payment", "receipt", "invoice", "total"])
        if viaggio >= 2, let ultima { return Appunto(.biglietto, scadenza: calendario.startOfDay(for: ultima).addingTimeInterval(giorno)) }
        // Una prova di pagamento può servire anche dopo anni.
        if paga >= 2, importo { return Appunto(.pagamento) }
        if quante(["spedizione", "tracciamento", "tracking", "in consegna", "pacco", "corriere", "consegna", "consegnato", "spedito", "ordine", "delivery", "shipped", "parcel", "delivered"]) >= 2 {
            return Appunto(.spedizione, scadenza: (ultima.map { $0.addingTimeInterval(14 * giorno) }).flatMap { u in dopo(14).map { max(u, $0) } } ?? dopo(14))
        }
        if sconto >= 2 || (sconto == 1 && percento) { return Appunto(.offerta, scadenza: ultima.map { calendario.startOfDay(for: $0).addingTimeInterval(giorno) }) }
        if viaggio >= 3 { return Appunto(.biglietto) }
        if quante(["percorso", "km", "min", "avvia", "in auto", "a piedi", "indicazioni", "directions", "traffico", "arrivo"]) >= 3 { return Appunto(.percorso, scadenza: dopo(30)) }
        if quante(["mi piace", "commenti", "commento", "follower", "seguaci", "segui", "following", "seguiti", "repost", "visualizzazioni", "views", "likes", "like", "reel", "storie", "post"]) >= 2 { return Appunto(.social) }
        let orari = t.matches(#"\b([01]?\d|2[0-3])[:.][0-5]\d\b"#).count
        if quante(["online", "sta scrivendo", "ultimo accesso", "imessage", "messaggio", "consegnato", "letto", "ieri", "rispondi", "typing"]) + (orari >= 4 ? 2 : 0) >= 2 { return Appunto(.conversazione) }
        return Appunto(.altro)
    }
}

/// Testo senza accenti e maiuscole, per confrontare le parole.
/// Quello che si è capito leggendo uno screenshot. Il testo non si conserva: basta sapere che cos'è e quando scade.
public struct Contenuto: Sendable, Equatable {
    /// Vero se il testo è stato cercato, anche quando non ce n'è.
    public var letto: Bool
    public var appunto: Appunto?
    public init(letto: Bool = false, appunto: Appunto? = nil) { self.letto = letto; self.appunto = appunto }

    static let versione: UInt8 = 2

    func scrivi(_ s: inout Scrittore) {
        s.intero(Self.versione); s.intero(UInt8(letto ? 1 : 0))
        s.intero(appunto.map { $0.tipo.rawValue + 1 } ?? 0); s.reale(appunto?.scadenza?.timeIntervalSince1970 ?? 0)
    }

    init?(_ l: inout Lettore) {
        guard l.intero(UInt8.self) == Self.versione, let k = l.intero(UInt8.self), let a = l.intero(UInt8.self), let d = l.double() else { return nil }
        letto = k != 0
        appunto = a == 0 ? nil : Appunto.Tipo(rawValue: a - 1).map { Appunto($0, scadenza: d == 0 ? nil : Date(timeIntervalSince1970: d)) }
    }
}

public enum Testo {
    public static func liscio(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT")).lowercased()
            .replacingOccurrences(of: "’", with: "'").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    public static func parole(_ liscio: String) -> [String] { liscio.split { !($0.isLetter || $0.isNumber) }.map(String.init) }
}

extension String {
    /// I gruppi di ogni corrispondenza; quelli assenti sono vuoti.
    func matches(_ modello: String) -> [[String]] {
        guard let r = try? NSRegularExpression(pattern: modello, options: [.caseInsensitive]) else { return [] }
        return r.matches(in: self, range: NSRange(startIndex..., in: self)).map { m in
            (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: self).map { String(self[$0]) } ?? "" }
        }
    }
}

/// Trova le date scritte in italiano e in inglese.
public enum Datario {
    private static let nomi: [(String, Int)] = [
        ("gennaio", 1), ("febbraio", 2), ("marzo", 3), ("aprile", 4), ("maggio", 5), ("giugno", 6), ("luglio", 7), ("agosto", 8), ("settembre", 9), ("ottobre", 10), ("novembre", 11), ("dicembre", 12),
        ("january", 1), ("february", 2), ("march", 3), ("april", 4), ("may", 5), ("june", 6), ("july", 7), ("august", 8), ("september", 9), ("october", 10), ("november", 11), ("december", 12),
        ("gen", 1), ("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4), ("mag", 5), ("giu", 6), ("jun", 6), ("lug", 7), ("jul", 7), ("ago", 8), ("aug", 8), ("set", 9), ("sep", 9), ("sept", 9), ("ott", 10), ("oct", 10), ("nov", 11), ("dic", 12), ("dec", 12)]
    private static let numero = Dictionary(nomi, uniquingKeysWith: { a, _ in a })
    private static let elenco = nomi.map(\.0).sorted { $0.count > $1.count }.joined(separator: "|")

    public static func mese(_ parola: String) -> Int? { numero[parola] }

    public static func trova(_ testo: String, riferimento: Date?, calendario: Calendar) -> [Date] {
        var esito: [Date] = []
        func aggiungi(_ g: Int?, _ m: Int?, _ a: String) {
            guard let g, let m, (1...31).contains(g), (1...12).contains(m) else { return }
            func data(_ anno: Int) -> Date? {
                guard let d = calendario.date(from: DateComponents(year: anno, month: m, day: g, hour: 12)) else { return nil }
                // Il calendario trasforma il 31 aprile nel primo maggio: non è una data vera.
                let c = calendario.dateComponents([.month, .day], from: d)
                return c.month == m && c.day == g ? d : nil
            }
            if let x = Int(a) {
                let anno = x < 100 ? 2000 + x : x
                if (1950...2100).contains(anno), let d = data(anno) { esito.append(d) }
            } else if let riferimento {
                // Senza anno vale la volta più vicina, di preferenza dopo lo screenshot.
                let base = calendario.component(.year, from: riferimento)
                if let d = [base - 1, base, base + 1].compactMap(data).first(where: { $0 > riferimento.addingTimeInterval(-60 * 86_400) }) { esito.append(d) }
            }
        }
        for m in testo.matches(#"(?<![\d/.\-])(\d{1,2})[°ºª]?\s+(?:di\s+)?(\#(elenco))\b\.?(?:\s+(?:del\s+)?|,\s*)?((?:19|20)\d{2}\b)?"#) { aggiungi(Int(m[1]), numero[m[2].lowercased()], m[3]) }
        for m in testo.matches(#"\b(\#(elenco))\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b(?!\s*[:.]\d)(?:,?\s+((?:19|20)\d{2})\b)?"#) where !m[3].isEmpty { aggiungi(Int(m[2]), numero[m[1].lowercased()], m[3]) }
        for m in testo.matches(#"(?<![\d/.\-])(\d{1,2})[/.\-](\d{1,2})[/.\-]((?:19|20)?\d{2})(?![\d/.\-]*\d)"#) { aggiungi(Int(m[1]), Int(m[2]), m[3]) }
        for m in testo.matches(#"\b((?:19|20)\d{2})-(\d{2})-(\d{2})\b"#) { aggiungi(Int(m[3]), Int(m[2]), m[1]) }
        return esito
    }
}
