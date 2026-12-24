import Foundation

public struct Mittente: Hashable, Sendable {
    public var nome: String, indirizzo: String
    public init(nome: String, indirizzo: String) { self.nome = nome; self.indirizzo = indirizzo.lowercased() }

    /// Legge la riga "Da": `"Rossi, Anna" <anna@esempio.it>`, `anna@esempio.it`, `anna@esempio.it (Anna)`.
    public init?(_ riga: String) {
        let t = Codificate.sciogli(riga).trimmingCharacters(in: .whitespacesAndNewlines)
        var nome = "", posta = ""
        if let a = t.lastIndex(of: "<"), let z = t[a...].firstIndex(of: ">") { posta = String(t[t.index(after: a)..<z]); nome = String(t[..<a]) }
        else if let a = t.firstIndex(of: "("), let z = t.lastIndex(of: ")"), a < z { posta = String(t[..<a]); nome = String(t[t.index(after: a)..<z]) }
        else { posta = t }
        posta = posta.trimmingCharacters(in: .whitespaces).lowercased()
        guard posta.split(separator: "@", omittingEmptySubsequences: false).count == 2, !posta.hasPrefix("@"), !posta.hasSuffix("@"), !posta.contains(" ") else { return nil }
        nome = nome.replacingOccurrences(of: "\\\"", with: "\"").trimmingCharacters(in: CharacterSet(charactersIn: " \"'\t"))
        self.nome = nome.isEmpty || nome.lowercased() == posta ? "" : nome; indirizzo = posta
    }
    public var titolo: String { nome.isEmpty ? indirizzo : nome }
    /// Solo gli indirizzi normali entrano in una ricerca di Gmail: uno strano potrebbe cambiarne il senso.
    var cercabile: Bool { indirizzo.range(of: #"^[a-z0-9._%+\-=]+@[a-z0-9.\-]+$"#, options: .regularExpression) != nil }
}

/// Le parole codificate delle intestazioni di posta: `=?UTF-8?Q?Citt=C3=A0?=`.
public enum Codificate {
    public static func sciogli(_ s: String) -> String {
        guard s.contains("=?"), let r = try? NSRegularExpression(pattern: #"=\?([^?\s]+)\?([bBqQ])\?([^?\s]*)\?="#) else { return s }
        var esito = "", da = s.startIndex, resto = Data(), alfabeto = ""
        func versa() { if !resto.isEmpty { esito += testo(resto, alfabeto); resto = Data() } }
        for m in r.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let tutto = Range(m.range, in: s), let a = Range(m.range(at: 1), in: s), let k = Range(m.range(at: 2), in: s), let v = Range(m.range(at: 3), in: s) else { continue }
            let mezzo = s[da..<tutto.lowerBound], set = s[a].lowercased()
            // Fra due parole codificate lo spazio non conta, e un carattere può essere spezzato a metà fra l'una e l'altra.
            if !mezzo.allSatisfy(\.isWhitespace) || resto.isEmpty { versa(); esito += mezzo } else if set != alfabeto { versa() }
            alfabeto = set
            resto += s[k].lowercased() == "b" ? Data(base64Encoded: riempi(String(s[v]))) ?? Data() : quotata(String(s[v]))
            da = tutto.upperBound
        }
        versa(); return esito + s[da...]
    }
    private static func riempi(_ s: String) -> String { s + String(repeating: "=", count: (4 - s.count % 4) % 4) }
    private static func quotata(_ s: String) -> Data {
        var d = Data(), i = Array(s.utf8)[...]
        while let b = i.popFirst() {
            if b == UInt8(ascii: "_") { d.append(32) } else if b == UInt8(ascii: "="), i.count >= 2, let n = UInt8(String(decoding: i.prefix(2), as: UTF8.self), radix: 16) { d.append(n); i = i.dropFirst(2) } else { d.append(b) }
        }
        return d
    }
    private static func testo(_ d: Data, _ alfabeto: String) -> String {
        let latino = alfabeto.hasPrefix("iso-8859") || alfabeto.hasPrefix("windows-125")
        return (latino ? String(data: d, encoding: alfabeto.hasPrefix("iso") ? .isoLatin1 : .windowsCP1252) : nil) ?? String(decoding: d, as: UTF8.self)
    }
}

/// Come ci si può disiscrivere, secondo le intestazioni del messaggio.
public enum Iscrizione: Hashable, Sendable {
    /// Con una sola richiesta, come prevede la RFC 8058. Si manda solo dopo il sì di chi legge.
    case unTocco(URL)
    /// C'è una pagina da aprire.
    case pagina(URL)
    case nessuna

    /// `righe` sono le intestazioni nell'ordine in cui arrivano, anche ripetute.
    public static func leggi(_ righe: [(nome: String, valore: String)]) -> Iscrizione {
        func tutte(_ n: String) -> [String] { righe.filter { $0.nome.caseInsensitiveCompare(n) == .orderedSame }.map(\.valore) }
        // Due righe uguali sono ambigue: non si sa quale sia firmata.
        guard let dove = tutte("List-Unsubscribe").first, tutte("List-Unsubscribe").count == 1 else { return .nessuna }
        let indirizzi = dove.matches(#"<\s*([^>]+?)\s*>"#).compactMap { URL(string: $0[1].filter { !$0.isWhitespace }) }
        guard let u = indirizzi.first(where: { $0.scheme?.lowercased() == "https" && $0.host?.isEmpty == false && $0.user == nil }) else { return .nessuna }
        let post = tutte("List-Unsubscribe-Post").map { $0.filter { !$0.isWhitespace }.lowercased() }
        return post == ["list-unsubscribe=one-click"] && firmate(tutte("DKIM-Signature"), tutte("Authentication-Results")) ? .unTocco(u) : .pagina(u)
    }

    /// Vero se una firma riconosciuta valida da Gmail copre tutte e due le righe della disiscrizione.
    static func firmate(_ firme: [String], _ esiti: [String]) -> Bool {
        // Conta solo quello che ha verificato Gmail: le altre righe possono averle scritte chiunque.
        guard let e = esiti.first(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("mx.google.com") }) else { return false }
        let buone = e.split(separator: ";").map(String.init).filter { $0.range(of: #"\bdkim=pass\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
        return firme.contains { f in
            var campi: [String: String] = [:]
            for p in f.split(separator: ";") { let x = p.split(separator: "=", maxSplits: 1).map(String.init); if x.count == 2 { campi[x[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = x[1].filter { !$0.isWhitespace } } }
            let coperte = Set((campi["h"] ?? "").lowercased().split(separator: ":").map(String.init))
            guard coperte.isSuperset(of: ["list-unsubscribe", "list-unsubscribe-post"]), let d = campi["d"]?.lowercased(), !d.isEmpty else { return false }
            return buone.contains { b in
                if let k = b.matches(#"header\.b="?([A-Za-z0-9+/]+)"#).first?[1] { return campi["b"]?.hasPrefix(k) == true }
                let i = b.matches(#"header\.[id]=@?([^\s;]+)"#).first?[1].lowercased() ?? ""
                return i == d || i.hasSuffix("." + d)
            }
        }
    }
}

public struct Messaggio: Identifiable, Hashable, Sendable {
    public var id: String, mittente: Mittente?, oggetto: String, data: Date, byte: Int64, etichette: Set<String>, iscrizione: Iscrizione
    public init(id: String, mittente: Mittente?, oggetto: String, data: Date, byte: Int64, etichette: Set<String> = [], iscrizione: Iscrizione = .nessuna) {
        self.id = id; self.mittente = mittente; self.oggetto = oggetto; self.data = data; self.byte = byte; self.etichette = etichette; self.iscrizione = iscrizione
    }

    /// Le stesse protezioni della ricerca, ricontrollate sul messaggio letto: importante, con stella, inviato, con un'etichetta tua, o recente.
    public func protetto(_ adesso: Date, giorni: Int) -> Bool {
        !etichette.isDisjoint(with: ["IMPORTANT", "STARRED", "SENT", "DRAFT", "CHAT"]) || etichette.contains { $0.hasPrefix("Label_") } || data > adesso.addingTimeInterval(-Double(giorni) * 86_400)
    }
}

/// Che cosa si cerca nella posta. Le protezioni sono dentro la ricerca: non c'è modo di farne una senza.
public struct Filtro: Hashable, Sendable {
    public enum Cesto: String, CaseIterable, Sendable {
        /// Promozioni, social e forum.
        case pubblicita
        /// Avvisi automatici, solo se hanno più di un anno: fra i recenti ci sono conferme che servono ancora.
        case avvisi
        case codici, pesanti
        public var giorni: Int { switch self { case .pubblicita, .pesanti: 30; case .avvisi: 365; case .codici: 2 } }
    }
    public var cesto: Cesto, da: Mittente?
    public init(_ cesto: Cesto, da: Mittente? = nil) { self.cesto = cesto; self.da = da }

    /// La ricerca con le parole di Gmail.
    public var testo: String {
        let cosa = switch cesto {
        case .pubblicita: "{category:promotions category:social category:forums}"
        case .avvisi: "category:updates"
        case .codici: "subject:(codice OR code OR otp OR passcode OR verifica OR verification)"
        case .pesanti: "larger:5M"
        }
        return ([cosa, "older_than:\(cesto.giorni)d", "-is:important -is:starred has:nouserlabels -in:sent -in:drafts -in:chats -category:purchases -category:reservations"] + (da.map { ["from:\($0.indirizzo)"] } ?? [])).joined(separator: " ")
    }
}

/// Una casella di posta: quella vera di Gmail o quella finta delle prove.
public protocol Cassetta: Sendable {
    func indirizzo() async throws -> String
    func elenco(_ f: Filtro, pagina: String?) async throws -> (ids: [String], prossima: String?)
    func leggi(_ id: String) async throws -> Messaggio
    /// Se hai mai scritto a questo indirizzo: allora è una persona, non un mucchio di posta.
    func haScritto(a m: Mittente) async throws -> Bool
    func cestina(_ ids: [String]) async throws
    func ripristina(_ ids: [String]) async throws
}

/// Tutto quello che arriva da un mittente.
public struct Mazzetto: Identifiable, Hashable, Sendable {
    public var id: String { cesto.rawValue + "|" + mittente.indirizzo }
    public var mittente: Mittente, cesto: Filtro.Cesto, messaggi: [String]
    /// I messaggi letti davvero, dal più recente. Dal loro peso si stima quello degli altri.
    public var campione: [Messaggio]
    public var esatto: Bool { campione.count >= messaggi.count }
    public var byte: Int64 { campione.isEmpty ? 0 : Int64(Double(campione.reduce(0) { $0 + $1.byte }) / Double(campione.count) * Double(messaggi.count)) }
    public var iscrizione: Iscrizione { campione.map(\.iscrizione).first { $0 != .nessuna } ?? .nessuna }
    public init(mittente: Mittente, cesto: Filtro.Cesto, messaggi: [String], campione: [Messaggio]) { self.mittente = mittente; self.cesto = cesto; self.messaggi = messaggi; self.campione = campione }
}

/// Divide la posta per mittente senza leggerla tutta. Un elenco costa quattro volte meno di un messaggio solo e ne contiene cinquecento:
/// si legge un messaggio a caso, si scopre chi lo manda, si chiede l'elenco di tutti i suoi e si toglie dal mucchio. A caso, chi ha mandato di più esce per primo.
public struct Spoglio: Sendable {
    public struct Punto: Sendable { public var trovati: [Mazzetto], restano: Int, totale: Int }
    let cassetta: any Cassetta, adesso: Date
    /// I mittenti che hai già deciso di tenere.
    let tenuti: Set<String>
    private let conosciuti = Conosciuti()
    public init(_ cassetta: any Cassetta, adesso: Date = Date(), tenuti: Set<String> = []) { self.cassetta = cassetta; self.adesso = adesso; self.tenuti = tenuti }

    private actor Conosciuti { var note: [String: Bool] = [:]; func nota(_ k: String) -> Bool? { note[k] }; func segna(_ k: String, _ v: Bool) { note[k] = v } }
    private func persona(_ m: Mittente) async throws -> Bool {
        if let n = await conosciuti.nota(m.indirizzo) { return n }
        // Un indirizzo che non si può cercare non si può nemmeno escludere: si lascia stare.
        let si = m.cercabile ? try await cassetta.haScritto(a: m) : true
        await conosciuti.segna(m.indirizzo, si); return si
    }

    func tutti(_ f: Filtro, massimo: Int = 100_000) async throws -> [String] {
        var ids: [String] = [], pagina: String?, visti = Set<String>()
        repeat {
            try Task.checkCancellation()
            let e = try await cassetta.elenco(f, pagina: pagina)
            ids += e.ids.filter { visti.insert($0).inserted }; pagina = e.prossima
        } while pagina != nil && ids.count < massimo
        return ids
    }

    public func mittenti(_ cesto: Filtro.Cesto, seme: UInt64 = 1, avviso: @Sendable (Punto) async -> Void = { _ in }) async throws -> [Mazzetto] {
        var resto = try await tutti(Filtro(cesto)), esito: [Mazzetto] = [], caso = Caso(seme: seme)
        let totale = resto.count
        await avviso(Punto(trovati: [], restano: totale, totale: totale))
        while !resto.isEmpty {
            try Task.checkCancellation()
            let id = resto[Int.random(in: 0..<resto.count, using: &caso)]
            guard let m = try await leggi(id, cesto), let chi = m.mittente, chi.cercabile else { resto.removeAll { $0 == id }; continue }
            let suoi = try await tutti(Filtro(cesto, da: chi)), mio = Set(suoi), nel = resto.filter { mio.contains($0) || $0 == id }
            resto.removeAll { mio.contains($0) || $0 == id }
            if !tenuti.contains(chi.indirizzo), try await !persona(chi) { esito.append(Mazzetto(mittente: chi, cesto: cesto, messaggi: nel, campione: [m])) }
            await avviso(Punto(trovati: esito.sorted(by: Self.prima), restano: resto.count, totale: totale))
        }
        return esito.sorted(by: Self.prima)
    }

    public static func prima(_ a: Mazzetto, _ b: Mazzetto) -> Bool { (a.byte, a.messaggi.count, b.id) > (b.byte, b.messaggi.count, a.id) }

    /// Il peso di un mucchio stimato su un messaggio solo può sbagliare di molto: dei più grossi se ne leggono altri, sparsi nel tempo.
    /// Se fra questi ne spunta uno di un altro mittente la ricerca non era precisa, e restano solo i messaggi letti davvero.
    public func affina(_ m: Mazzetto, letture: Int = 4) async throws -> Mazzetto {
        var n = m; let gia = Set(m.campione.map(\.id)), altri = m.messaggi.filter { !gia.contains($0) }
        guard !altri.isEmpty else { return m }
        let quanti = min(letture, altri.count); var sbagliato = false
        for k in 0..<quanti {
            try Task.checkCancellation()
            guard let x = try await leggi(altri[k * altri.count / quanti], m.cesto) else { continue }
            if x.mittente?.indirizzo == m.mittente.indirizzo { n.campione.append(x) } else { sbagliato = true }
        }
        n.campione.sort { $0.data > $1.data }
        if sbagliato { n.messaggi = n.campione.map(\.id) }
        return n
    }

    /// Un messaggio per volta, con il peso vero: codici scaduti e allegati pesanti.
    public func singoli(_ cesto: Filtro.Cesto, massimo: Int = 200, avviso: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws -> [Messaggio] {
        let ids = Array(try await tutti(Filtro(cesto), massimo: massimo).prefix(massimo)); var esito: [Messaggio] = []
        for (i, id) in ids.enumerated() {
            try Task.checkCancellation()
            if let m = try await leggi(id, cesto), let chi = m.mittente, !tenuti.contains(chi.indirizzo), cesto != .codici || Self.codice(m.oggetto), try await !persona(chi) { esito.append(m) }
            if i % 5 == 4 || i == ids.count - 1 { await avviso(i + 1, ids.count) }
        }
        return esito.sorted { cesto == .pesanti ? ($0.byte, $0.id) > ($1.byte, $1.id) : ($0.data, $0.id) > ($1.data, $1.id) }
    }

    /// Niente se il messaggio è protetto, non c'è più o non si capisce. Se invece manca la rete o l'accesso, l'errore passa: non si va avanti alla cieca.
    private func leggi(_ id: String, _ c: Filtro.Cesto) async throws -> Messaggio? {
        do { let m = try await cassetta.leggi(id); return m.protetto(adesso, giorni: c.giorni) ? nil : m } catch Guasto.assente { return nil } catch Guasto.incomprensibile { return nil }
    }

    /// Un codice usa e getta, riconosciuto dall'oggetto. Quelli di recupero e gli sconti non sono da buttare.
    public static func codice(_ oggetto: String) -> Bool {
        let t = Testo.liscio(oggetto)
        if ["recupero", "recovery", "backup", "sconto", "coupon", "promo", "discount", "voucher", "fiscale", "cliente", "source code", "code review", "qr", "postale", "iban", "prenotazione", "booking", "biglietto", "password"].contains(where: t.contains) { return false }
        if ["codice di verifica", "codice di sicurezza", "codice di conferma", "codice di accesso", "codice otp", "codice temporaneo", "codice monouso", "il tuo codice", "verification code", "security code", "login code", "sign-in code", "your code", "access code", "one-time code", "one time code", "passcode", "usa e getta"].contains(where: t.contains) { return true }
        return t.range(of: #"\b(codice|code|otp)\b.*\b\d{4,8}\b|\b\d{4,8}\b.*\b(codice|code|otp)\b"#, options: .regularExpression) != nil
    }

    /// Quello che si sposta davvero: subito prima si rifà la ricerca, così un messaggio che nel frattempo hai segnato importante resta dov'è.
    public func daCestinare(_ m: Mazzetto) async throws -> [String] {
        let ora = Set(try await tutti(Filtro(m.cesto, da: m.mittente)))
        return m.messaggi.filter(ora.contains)
    }
    public func daCestinare(_ singoli: [Messaggio], _ cesto: Filtro.Cesto) async throws -> [String] {
        var via: [String] = []
        for m in singoli { try Task.checkCancellation(); if try await leggi(m.id, cesto) != nil { via.append(m.id) } }
        return via
    }
}
