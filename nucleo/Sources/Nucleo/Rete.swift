import Foundation

/// Una richiesta a Google, scritta per intero qui perché si possa provare senza rete.
public struct Richiesta: Sendable, Equatable {
    public var metodo: String, indirizzo: URL, corpo: Data?, tipo: String?
    public init(_ indirizzo: URL, metodo: String = "GET", corpo: Data? = nil, tipo: String? = nil) { self.indirizzo = indirizzo; self.metodo = metodo; self.corpo = corpo; self.tipo = tipo }

    /// I valori si codificano a mano: `URLComponents` lascia passare il "+", che per il server è uno spazio.
    public static func codifica(_ s: String) -> String {
        s.utf8.map { b in
            switch b {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "-"), UInt8(ascii: "."), UInt8(ascii: "_"), UInt8(ascii: "~"): String(UnicodeScalar(b))
            default: String(format: "%%%02X", b)
            }
        }.joined()
    }
    public static func campi(_ v: [(String, String?)]) -> String { v.compactMap { k, x in x.map { "\(k)=\(codifica($0))" } }.joined(separator: "&") }
    static func url(_ base: String, _ v: [(String, String?)] = []) -> URL { let c = campi(v); return URL(string: c.isEmpty ? base : base + "?" + c)! }
}

public struct Risposta: Sendable {
    public var stato: Int, dati: Data
    /// Secondi che il server chiede di aspettare.
    public var attesa: Double?
    public init(stato: Int = 200, dati: Data = Data(), attesa: Double? = nil) { self.stato = stato; self.dati = dati; self.attesa = attesa }
}

/// Chi porta le richieste a destinazione: nell'app è la rete con l'accesso di Google, nelle prove una finta.
public protocol Trasporto: Sendable { func manda(_ r: Richiesta) async throws -> Risposta }

public enum Guasto: Error, Equatable, Sendable {
    /// L'accesso non vale più: bisogna ricollegarsi.
    case accesso
    /// Accesso riuscito, ma senza il permesso che serve.
    case permesso
    /// Nel progetto Google manca l'attivazione del servizio.
    case spento
    case troppeRichieste, assente, annullato, incomprensibile, senzaRete
    /// Il Portachiavi non si apre finché l'iPhone è bloccato. L'accesso c'è ancora.
    case bloccato
    case server(Int)
    /// Una risposta riuscita che però non si legge. Il dettaglio dice quale, senza niente di personale.
    case illeggibile(String)

    public var testo: String {
        switch self {
        case .accesso: "Google ha chiuso l'accesso: collegati di nuovo. Se succede ogni settimana il tuo progetto Google è ancora in prova, e la guida di Largo spiega come sistemarlo."
        case .permesso: "Manca il permesso. Collegati di nuovo e lascia la spunta sulla casella che Google ti mostra."
        case .spento: "Nel tuo progetto Google questo servizio è spento. Attivalo e riprova."
        case .troppeRichieste: "Google chiede di rallentare. Riprova fra qualche minuto."
        case .assente: "Non c'è più."
        case .annullato: "Collegamento annullato."
        case .incomprensibile: "Google ha risposto in un modo che Largo non capisce. Non è stato toccato niente."
        case let .illeggibile(d): "Google ha risposto in un modo che Largo non capisce (\(d)). Non è stato toccato niente."
        case .senzaRete: "Non c'è rete. Riprova quando torna."
        case .bloccato: "L'iPhone era bloccato. Riprova adesso."
        case let .server(n): "Google non risponde (errore \(n)). Riprova più tardi."
        }
    }

    private struct Errore: Decodable { struct Dentro: Decodable { struct Voce: Decodable { var reason: String? }; var message: String?, status: String?, errors: [Voce]? }; var error: Dentro }
    static func leggi(_ r: Risposta) -> Guasto {
        let e = (try? JSONDecoder().decode(Errore.self, from: r.dati))?.error, motivi = Set((e?.errors ?? []).compactMap(\.reason))
        switch r.stato {
        case 401: return .accesso
        case 404: return .assente
        case 429: return .troppeRichieste
        case 403:
            if !motivi.isDisjoint(with: ["rateLimitExceeded", "userRateLimitExceeded", "dailyLimitExceeded", "quotaExceeded"]) || e?.status == "RESOURCE_EXHAUSTED" { return .troppeRichieste }
            if motivi.contains("accessNotConfigured") || e?.message?.contains("has not been used in project") == true { return .spento }
            return .permesso
        default: return .server(r.stato)
        }
    }
    var passeggero: Bool { switch self { case .troppeRichieste: true; case let .server(n): n >= 500; default: false } }
    /// Da solo si può risolvere: tornando nell'app vale la pena riprovare senza che lo chieda chi la usa.
    public var temporaneo: Bool { self == .senzaRete || self == .bloccato || passeggero }
}

/// Google conta le unità spese in un minuto. Largo si tiene sotto il limite invece di farsi respingere.
public actor Ritmo {
    private let massimo: Int
    private let ora: @Sendable () -> Date
    private let dormi: @Sendable (Double) async throws -> Void
    private var spese: [(quando: Date, unita: Int)] = []
    public private(set) var totale = 0

    public init(alMinuto massimo: Int, ora: @escaping @Sendable () -> Date = { Date() }, dormi: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1e9)) }) { self.massimo = massimo; self.ora = ora; self.dormi = dormi }

    public func spendi(_ unita: Int) async throws {
        while true {
            try Task.checkCancellation()
            let adesso = ora()
            spese.removeAll { adesso.timeIntervalSince($0.quando) >= 60 }
            if spese.isEmpty || spese.reduce(unita, { $0 + $1.unita }) <= massimo { spese.append((adesso, unita)); totale += unita; return }
            try await dormi(max(0.05, 60 - adesso.timeIntervalSince(spese[0].quando)))
        }
    }
}

/// Manda una richiesta, aspetta e riprova quando Google è occupato, traduce gli errori.
public struct Cliente: Sendable {
    let trasporto: any Trasporto, ritmo: Ritmo
    let dormi: @Sendable (Double) async throws -> Void
    public init(_ trasporto: any Trasporto, ritmo: Ritmo, dormi: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1e9)) }) { self.trasporto = trasporto; self.ritmo = ritmo; self.dormi = dormi }

    @discardableResult public func manda(_ r: Richiesta, costo: Int) async throws -> Risposta {
        var prova = 0
        while true {
            try await ritmo.spendi(costo)
            let e: Risposta
            // Per leggere una casella grande servono centinaia di richieste: un attimo senza rete non deve buttare via tutto. Ripeterle non fa danni.
            do { e = try await trasporto.manda(r) } catch Guasto.senzaRete where prova < 3 { try await dormi(pow(2, Double(prova))); prova += 1; continue }
            if (200..<300).contains(e.stato) { return e }
            let g = Guasto.leggi(e)
            guard g.passeggero, prova < 5 else { throw g }
            try await dormi(e.attesa ?? pow(2, Double(prova))); prova += 1
        }
    }

    public func chiedi<T: Decodable>(_ r: Richiesta, costo: Int, _ tipo: T.Type = T.self) async throws -> T {
        let e = try await manda(r, costo: costo)
        // Con `fields`, quando non trova niente Gmail risponde 204 senza corpo invece di un elenco vuoto. Solo il 204 vuol dire "niente": un 200 muto è un guasto, e non deve far credere che a qualcuno non si sia mai scritto.
        do { return try JSONDecoder().decode(T.self, from: e.stato == 204 ? Data("{}".utf8) : e.dati) } catch { throw Guasto.illeggibile("\(r.indirizzo.lastPathComponent), \(e.stato), \(e.dati.count) byte") }
    }
}

// MARK: Accesso

/// L'accesso con Google da un'app senza server: la pagina la apre iOS, Largo riceve solo un codice che vale una volta.
public struct Accesso: Sendable, Equatable {
    public static let posta = "https://www.googleapis.com/auth/gmail.modify", drive = "https://www.googleapis.com/auth/drive"
    /// Il codice pubblico del progetto Google, che finisce in `.apps.googleusercontent.com`. Non è un segreto.
    public var cliente: String
    public init?(_ testo: String) {
        let t = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.range(of: #"^[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com$"#, options: .regularExpression) != nil else { return nil }
        cliente = t
    }

    public var schema: String { "com.googleusercontent.apps." + cliente.replacingOccurrences(of: ".apps.googleusercontent.com", with: "") }
    var ritorno: String { schema + ":/oauth2redirect" }

    public static func base64url(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }

    public func pagina(ambito: String, sfida: String, stato: String) -> URL {
        Richiesta.url("https://accounts.google.com/o/oauth2/v2/auth", [("client_id", cliente), ("redirect_uri", ritorno), ("response_type", "code"), ("scope", ambito), ("code_challenge", sfida), ("code_challenge_method", "S256"), ("state", stato)])
    }

    /// Il codice nell'indirizzo di ritorno. Se lo stato non è quello mandato, la risposta non è nostra e si butta.
    public func codice(da u: URL, stato: String) throws -> String {
        guard u.scheme == schema, let c = URLComponents(url: u, resolvingAgainstBaseURL: false) else { throw Guasto.incomprensibile }
        func valore(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value }
        guard valore("state") == stato else { throw Guasto.incomprensibile }
        if let e = valore("error") { throw e == "access_denied" ? Guasto.annullato : Guasto.permesso }
        guard let k = valore("code"), !k.isEmpty else { throw Guasto.incomprensibile }
        return k
    }

    private func modulo(_ u: String, _ v: [(String, String?)]) -> Richiesta { Richiesta(URL(string: u)!, metodo: "POST", corpo: Data(Richiesta.campi(v).utf8), tipo: "application/x-www-form-urlencoded") }
    public func scambia(codice: String, verifica: String) -> Richiesta { modulo("https://oauth2.googleapis.com/token", [("client_id", cliente), ("code", codice), ("code_verifier", verifica), ("grant_type", "authorization_code"), ("redirect_uri", ritorno)]) }
    public func rinnova(_ gettone: String) -> Richiesta { modulo("https://oauth2.googleapis.com/token", [("client_id", cliente), ("refresh_token", gettone), ("grant_type", "refresh_token")]) }
    /// Scollegando, il permesso si toglie anche da Google.
    public func revoca(_ gettone: String) -> Richiesta { modulo("https://oauth2.googleapis.com/revoke", [("token", gettone)]) }
}

/// Le chiavi che Google consegna: una breve, da rinnovare ogni ora, e una per rinnovarla. Stanno solo nel Portachiavi.
public struct Gettoni: Codable, Sendable, Equatable {
    public var breve: String, scade: Date, rinnovo: String
    public func valido(_ ora: Date) -> Bool { ora < scade.addingTimeInterval(-60) }

    private struct Grezzo: Decodable { var access_token: String?, expires_in: Double?, refresh_token: String?, scope: String?, error: String? }
    /// `ambito` è il permesso chiesto: chi toglie la spunta nella pagina di Google entra lo stesso, ma senza.
    public static func leggi(_ r: Risposta, ambito: String, ora: Date, prima: Gettoni? = nil) throws -> Gettoni {
        guard let g = try? JSONDecoder().decode(Grezzo.self, from: r.dati) else { throw r.stato >= 500 ? Guasto.server(r.stato) : Guasto.incomprensibile }
        if let e = g.error { throw e == "invalid_grant" ? Guasto.accesso : r.stato >= 500 ? Guasto.server(r.stato) : Guasto.permesso }
        guard let b = g.access_token, let k = g.refresh_token ?? prima?.rinnovo else { throw Guasto.incomprensibile }
        if let s = g.scope, !s.split(separator: " ").contains(Substring(ambito)) { throw Guasto.permesso }
        return Gettoni(breve: b, scade: ora.addingTimeInterval(g.expires_in ?? 3_000), rinnovo: k)
    }
}
