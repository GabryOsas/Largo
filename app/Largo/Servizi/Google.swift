import AuthenticationServices
import CryptoKit
import Security
import UIKit
import Nucleo

/// I due servizi di Google. Ognuno si collega da sé, con il suo permesso.
enum Servizio: String, CaseIterable, Identifiable {
    case posta, drive
    var id: String { rawValue }
    var nome: String { self == .posta ? "Gmail" : "Drive" }
    /// Il marchio del servizio, nei suoi colori.
    var marchio: String { self == .posta ? "Gmail" : "Drive" }
    var ambito: String { self == .posta ? Accesso.posta : Accesso.drive }
    var alMinuto: Int { self == .posta ? Gmail.alMinuto : Drive.alMinuto }
    var cestino: URL { URL(string: self == .posta ? "https://mail.google.com/mail/#trash" : "https://drive.google.com/drive/trash")! }
    func quanti(_ n: Int) -> String { "\(Formati.numero(n)) \(self == .posta ? "mail" : "file")" }
}

/// L'accesso a Google. La password la vede solo la pagina di Google, aperta da iOS; qui arrivano le chiavi, che stanno nel Portachiavi di questo iPhone.
@MainActor @Observable final class Google {
    static let condiviso = Google()
    private(set) var collegati: Set<Servizio>
    /// Il codice pubblico del progetto Google di chi usa l'app.
    var cliente: String { didSet { UserDefaults.standard.set(cliente, forKey: "clienteGoogle") } }
    @ObservationIgnored private var finestra: ASWebAuthenticationSession?
    @ObservationIgnored private let ancora = Ancora()
    @ObservationIgnored let finti: Bool

    private init() {
        #if DEBUG
        finti = UserDefaults.standard.bool(forKey: "serviziFinti")
        #else
        finti = false
        #endif
        cliente = UserDefaults.standard.string(forKey: "clienteGoogle") ?? ""
        // Con l'iPhone bloccato il Portachiavi non risponde: non vuol dire che l'accesso non ci sia più.
        collegati = finti ? Set(Servizio.allCases) : Set(Servizio.allCases.filter { if case .niente = Portachiavi.leggi($0) { false } else { true } })
        // Le chiavi salvate dalle versioni di prima si leggevano solo a schermo sbloccato: si riscrivono con la regola nuova.
        for s in collegati { if case let .chiavi(g) = Portachiavi.leggi(s) { Portachiavi.scrivi(s, g) } }
    }

    var accesso: Accesso? { Accesso(cliente) }

    func collega(_ s: Servizio) async throws {
        guard let a = accesso else { throw Guasto.incomprensibile }
        let verifica = Self.caso(), stato = Self.caso(), sfida = Accesso.base64url(Data(SHA256.hash(data: Data(verifica.utf8))))
        let torna: URL = try await withCheckedThrowingContinuation { c in
            let f = ASWebAuthenticationSession(url: a.pagina(ambito: s.ambito, sfida: sfida, stato: stato), callback: .customScheme(a.schema)) { u, e in
                if let u { c.resume(returning: u) } else { c.resume(throwing: (e as? ASWebAuthenticationSessionError)?.code == .canceledLogin ? Guasto.annullato : e ?? Guasto.annullato) }
            }
            f.presentationContextProvider = ancora; finestra = f
            if !f.start() { c.resume(throwing: Guasto.annullato) }
        }
        finestra = nil
        let g = try Gettoni.leggi(try await Rete.manda(a.scambia(codice: try a.codice(da: torna, stato: stato), verifica: verifica)), ambito: s.ambito, ora: .now)
        guard Portachiavi.scrivi(s, g) else { throw Guasto.bloccato }
        // Può essere un altro indirizzo: quello che era stato letto prima non c'entra più.
        Stanza.dimenticaLetto(); collegati.insert(s)
    }

    /// Toglie il permesso anche da Google, non solo dall'iPhone.
    func scollega(_ s: Servizio) async {
        let g = Portachiavi.leggi(s)
        Portachiavi.togli(s); collegati.remove(s); Stanza.dimenticaLetto()
        if case let .chiavi(g) = g, let a = accesso { _ = try? await Rete.manda(a.revoca(g.rinnovo)) }
    }

    /// Google ha detto chiaramente che l'accesso non vale più: solo allora si torna alla pagina per collegarsi.
    func scaduto(_ s: Servizio) { Portachiavi.togli(s); collegati.remove(s); Stanza.dimenticaLetto() }

    private func cliente(_ s: Servizio) -> Cliente? { accesso.map { Cliente(ReteGoogle(s, $0), ritmo: Ritmo(alMinuto: s.alMinuto)) } }
    func cassetta() -> (any Cassetta)? {
        #if DEBUG
        if finti { return PostaFinta(lentezza: 0.03) }
        #endif
        return cliente(.posta).map { Gmail($0) }
    }
    func deposito() -> (any Deposito)? {
        #if DEBUG
        if finti { return DriveFinto(lentezza: 0.2) }
        #endif
        return cliente(.drive).map { Drive($0) }
    }

    private static func caso() -> String { Accesso.base64url(Data((0..<32).map { _ in UInt8.random(in: 0...255) })) }

    private final class Ancora: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            MainActor.assumeIsolated { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor() }
        }
    }
}

/// Le richieste vere. Niente cookie, niente copie su disco.
enum Rete {
    private static let sessione: URLSession = { let c = URLSessionConfiguration.ephemeral; c.httpCookieStorage = nil; c.httpShouldSetCookies = false; c.urlCache = nil; c.urlCredentialStorage = nil; c.timeoutIntervalForRequest = 40; return URLSession(configuration: c) }()

    static func manda(_ r: Richiesta, chiave: String? = nil, segui: Bool = true) async throws -> Risposta {
        var q = URLRequest(url: r.indirizzo); q.httpMethod = r.metodo; q.httpBody = r.corpo
        if let t = r.tipo { q.setValue(t, forHTTPHeaderField: "Content-Type") }
        if let chiave { q.setValue("Bearer " + chiave, forHTTPHeaderField: "Authorization") }
        do {
            let (d, x) = try await sessione.data(for: q, delegate: segui ? nil : Fermo())
            let h = x as? HTTPURLResponse
            return Risposta(stato: h?.statusCode ?? 0, dati: d, attesa: h?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init))
        } catch let e as URLError { if e.code == .cancelled { throw CancellationError() }; throw Guasto.senzaRete }
    }

    /// La disiscrizione della RFC 8058: una richiesta sola, senza seguire chi prova a mandare altrove.
    static func disiscrivi(_ i: Iscrizione) async -> Bool {
        guard let r = i.richiesta, let e = try? await manda(r, segui: false) else { return false }
        return (200..<300).contains(e.stato)
    }

    private final class Fermo: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
}

/// Mette la chiave alle richieste e la rinnova quando scade, una volta sola anche se la chiedono in tanti.
actor ReteGoogle: Trasporto {
    private let servizio: Servizio, accesso: Accesso
    private var rinnovo: Task<Gettoni, Error>?
    /// Lette una volta, le chiavi restano qui: a metà di una lettura non si dipende più dal Portachiavi.
    private var tenute: Gettoni?
    init(_ s: Servizio, _ a: Accesso) { servizio = s; accesso = a }

    private func chiavi() async throws -> Gettoni {
        if let tenute { return tenute }
        for _ in 0..<20 {
            switch Portachiavi.leggi(servizio) {
            case let .chiavi(g): tenute = g; return g
            case .niente: throw Guasto.accesso
            // L'iPhone è appena stato acceso o è bloccato: si aspetta, l'accesso c'è ancora.
            case .chiuso: try await Task.sleep(for: .seconds(1))
            }
        }
        throw Guasto.bloccato
    }

    /// `rifiutata` è la chiave che Google non ha accettato: se intanto è già stata cambiata, basta quella nuova.
    private func chiave(rifiutata: String? = nil) async throws -> String {
        let g = try await chiavi()
        if g.breve != rifiutata, g.valido(.now) { return g.breve }
        if let rinnovo { return try await rinnovo.value.breve }
        let t = Task { [servizio, accesso] in
            let n = try Gettoni.leggi(try await Rete.manda(accesso.rinnova(g.rinnovo)), ambito: servizio.ambito, ora: .now, prima: g)
            Portachiavi.scrivi(servizio, n); return n
        }
        rinnovo = t; defer { rinnovo = nil }
        let n = try await t.value; tenute = n
        return n.breve
    }

    func manda(_ r: Richiesta) async throws -> Risposta {
        let k = try await chiave(), e = try await Rete.manda(r, chiave: k)
        guard e.stato == 401 else { return e }
        // La chiave può essere stata tolta prima della scadenza: se ne chiede una nuova, una volta sola.
        let u = try await Rete.manda(r, chiave: try await chiave(rifiutata: k))
        // Rifiutata anche quella appena fatta: è un guaio di Google, non un accesso scaduto. Non si scollega nessuno.
        if u.stato == 401 { throw Guasto.server(401) }
        return u
    }
}

/// Le chiavi di Google, su questo iPhone e mai copiate su altri dispositivi.
/// Si leggono anche se lo schermo si blocca a metà di una lettura: prima bastava quello per far sembrare l'accesso scaduto.
enum Portachiavi {
    enum Esito { case chiavi(Gettoni), niente, chiuso }
    private static func voce(_ s: Servizio) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "largo.google", kSecAttrAccount: s.rawValue] }
    static func leggi(_ s: Servizio) -> Esito {
        var x: CFTypeRef?
        switch SecItemCopyMatching(voce(s).merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 } as CFDictionary, &x) {
        case errSecSuccess: return (x as? Data).flatMap { try? JSONDecoder().decode(Gettoni.self, from: $0) }.map(Esito.chiavi) ?? .niente
        case errSecItemNotFound: return .niente
        default: return .chiuso
        }
    }
    /// Prima si prova a cambiare quella che c'è: se la scrittura non riesce, la chiave di prima resta.
    @discardableResult static func scrivi(_ s: Servizio, _ g: Gettoni) -> Bool {
        guard let d = try? JSONEncoder().encode(g) else { return false }
        let nuova: [CFString: Any] = [kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let e = SecItemUpdate(voce(s) as CFDictionary, nuova as CFDictionary)
        return e == errSecSuccess || e == errSecItemNotFound && SecItemAdd(voce(s).merging(nuova) { $1 } as CFDictionary, nil) == errSecSuccess
    }
    static func togli(_ s: Servizio) { SecItemDelete(voce(s) as CFDictionary) }
}
