import Foundation
import Testing
@testable import Nucleo

private let oggi = giorno(2026, 12, 24)

/// Risponde con quello che gli si dice e ricorda che cosa gli hanno chiesto.
private actor Finto: Trasporto {
    var risposte: [Risposta], viste: [Richiesta] = []
    init(_ r: [Risposta]) { risposte = r }
    func manda(_ r: Richiesta) async throws -> Risposta { viste.append(r); return risposte.count > 1 ? risposte.removeFirst() : risposte[0] }
}
private func json(_ s: String, _ stato: Int = 200) -> Risposta { Risposta(stato: stato, dati: Data(s.utf8)) }
private func cliente(_ t: Finto) -> Cliente { Cliente(t, ritmo: Ritmo(alMinuto: 1_000_000), dormi: { _ in }) }

@Suite struct ProveMittenti {
    @Test func rigaDa() {
        #expect(Mittente("\"Rossi, Anna\" <Anna@Esempio.IT>") == Mittente(nome: "Rossi, Anna", indirizzo: "anna@esempio.it"))
        #expect(Mittente("anna@esempio.it")?.titolo == "anna@esempio.it")
        #expect(Mittente("anna@esempio.it (Anna R.)")?.nome == "Anna R.")
        #expect(Mittente("=?UTF-8?Q?Citt=C3=A0_Viva?= <n@citta.example>")?.nome == "Città Viva")
        #expect(Mittente("undisclosed-recipients:;") == nil); #expect(Mittente("") == nil); #expect(Mittente("a@b@c.it") == nil)
    }
    @Test func paroleCodificate() {
        #expect(Codificate.sciogli("=?utf-8?B?UGVyY2jDqQ==?=") == "Perché")
        // Una lettera accentata spezzata fra due parole, e lo spazio in mezzo che non conta.
        #expect(Codificate.sciogli("=?UTF-8?Q?Perch=C3?= =?UTF-8?Q?=A9_no?= fine") == "Perché no fine")
        #expect(Codificate.sciogli("=?ISO-8859-1?Q?Citt=E0?=") == "Città")
        #expect(Codificate.sciogli("Re: =?UTF-8?Q?ciao?= a tutti") == "Re: ciao a tutti"); #expect(Codificate.sciogli("2 =? 3") == "2 =? 3")
    }
    @Test func indirizziStraniNonSiCercano() {
        #expect(Mittente("a+b=c@liste.example")!.cercabile)
        #expect(!Mittente(nome: "", indirizzo: "x)-is:important(@a.example").cercabile); #expect(!Mittente(nome: "", indirizzo: "\"a\"@b.example").cercabile)
    }
}

@Suite struct ProveIscrizione {
    private func righe(_ via: String, post: String? = "List-Unsubscribe=One-Click", h: String = "from:to:subject:list-unsubscribe:list-unsubscribe-post", esito: String = "mx.google.com; dkim=pass header.i=@a.example header.s=k header.b=AbCd1234; spf=pass") -> [(nome: String, valore: String)] {
        [("List-Unsubscribe", via)] + (post.map { [("List-Unsubscribe-Post", $0)] } ?? []) + [("DKIM-Signature", "v=1; a=rsa-sha256; d=a.example; s=k;\r\n h=\(h);\r\n bh=xx==; b=AbCd\r\n 1234ZZ=="), ("Authentication-Results", esito)]
    }
    private let u = URL(string: "https://a.example/via?x=1")!
    @Test func unToccoSoloSeFirmata() {
        let v = "<mailto:via@a.example>, <https://a.example/via?x=1>"
        #expect(Iscrizione.leggi(righe(v)) == .unTocco(u))
        #expect(Iscrizione.leggi(righe(v, h: "from:list-unsubscribe")) == .pagina(u))
        #expect(Iscrizione.leggi(righe(v, post: nil)) == .pagina(u))
        #expect(Iscrizione.leggi(righe(v, esito: "mx.google.com; dkim=fail header.i=@a.example header.b=AbCd1234")) == .pagina(u))
        // La firma valida è di un altro, e questa non l'ha controllata nessuno.
        #expect(Iscrizione.leggi(righe(v, esito: "mx.google.com; dkim=pass header.i=@b.example header.b=QQQQ")) == .pagina(u))
        // Una riga scritta dal mittente non vale quanto quella di Gmail.
        #expect(Iscrizione.leggi(righe(v, esito: "mx.finta.example; dkim=pass header.i=@a.example header.b=AbCd1234")) == .pagina(u))
    }
    @Test func soloIndirizziSicuri() {
        #expect(Iscrizione.leggi(righe("<mailto:via@a.example>")) == .nessuna); #expect(Iscrizione.leggi(righe("<http://a.example/via>")) == .nessuna)
        #expect(Iscrizione.leggi(righe("<https://utente:chiave@a.example/via>")) == .nessuna); #expect(Iscrizione.leggi([]) == .nessuna)
        #expect(Iscrizione.leggi(righe("<https://a.example/via>") + [("List-Unsubscribe", "<https://b.example/>")]) == .nessuna)
    }
    @Test func richiestaSenzaAltro() {
        let r = Iscrizione.unTocco(u).richiesta!
        #expect(r.metodo == "POST"); #expect(r.corpo == Data("List-Unsubscribe=One-Click".utf8)); #expect(Iscrizione.pagina(u).richiesta == nil)
    }
}

@Suite struct ProveSpoglio {
    @Test func ogniRicercaPortaLeProtezioni() {
        for c in Filtro.Cesto.allCases { for d in [nil, Mittente(nome: "", indirizzo: "a@b.example")] {
            let t = Filtro(c, da: d).testo
            for p in ["-is:important", "-is:starred", "has:nouserlabels", "-in:sent", "-in:drafts", "-category:purchases", "-category:reservations", "older_than:"] { #expect(t.contains(p), "\(c) senza \(p)") }
            #expect(t.contains("from:a@b.example") == (d != nil))
        } }
        #expect(Filtro(.pubblicita).testo.contains("older_than:30d")); #expect(Filtro(.pesanti).testo.contains("older_than:30d")); #expect(Filtro(.avvisi).testo.contains("older_than:365d"))
    }

    @Test func divideTuttoPerMittente() async throws {
        let p = PostaFinta(adesso: oggi), s = Spoglio(p, adesso: oggi), g = try await s.mittenti(.pubblicita)
        let attesi = try await s.tutti(Filtro(.pubblicita)), miei = g.flatMap(\.messaggi)
        #expect(Set(miei).count == miei.count, "un messaggio in due mucchi")
        var persi = Set(attesi).subtracting(miei)
        for id in persi { if await p.messaggio(id)?.mittente?.indirizzo == "anna@esempio.example" { persi.remove(id) } }
        #expect(persi.isEmpty)
        for m in g { for id in m.messaggi { let x = await p.messaggio(id)!; #expect(x.mittente == m.mittente); #expect(!x.protetto(oggi, giorni: 30)) } }
        #expect(!g.contains { $0.mittente.indirizzo == "anna@esempio.example" }, "ha proposto una persona")
        #expect(g[0].byte >= g[1].byte)
    }

    @Test func costaPoco() async throws {
        let p = PostaFinta(adesso: oggi, quante: 12), n = await p.quante, s = Spoglio(p, adesso: oggi); _ = try await s.mittenti(.pubblicita)
        let u = await p.unita, letti = await p.letti
        #expect(n > 20_000); #expect(letti < 400); #expect(u < n * 20 / 20, "\(u) unità per \(n) messaggi")
    }

    @Test func iPiuGrossiEsconoPrima() async throws {
        let p = PostaFinta(adesso: oggi, quante: 12), s = Spoglio(p, adesso: oggi), n = Nota()
        _ = try await s.mittenti(.pubblicita) { await n.segna($0) }
        let punti = await n.punti
        #expect(punti[min(25, punti.count - 1)] < punti[0] / 3, "dopo 25 mittenti resta ancora troppo: \(punti.prefix(26))"); #expect(punti.last == 0)
    }
    private actor Nota { var punti: [Int] = []; func segna(_ p: Spoglio.Punto) { punti.append(p.restano) } }

    @Test func gliAvvisiSoloVecchi() async throws {
        let p = PostaFinta(adesso: oggi), g = try await Spoglio(p, adesso: oggi).mittenti(.avvisi)
        #expect(!g.isEmpty); #expect(!g.contains { $0.mittente.indirizzo.contains("banca") }, "propone la banca")
        for m in g { for id in m.messaggi { #expect(await p.messaggio(id)!.data < oggi.addingTimeInterval(-365 * 86_400)) } }
    }

    @Test func chiTieniNonTorna() async throws {
        let g = try await Spoglio(PostaFinta(adesso: oggi), adesso: oggi, tenuti: ["news@volabasso.example"]).mittenti(.pubblicita)
        #expect(!g.isEmpty); #expect(!g.contains { $0.mittente.indirizzo == "news@volabasso.example" })
    }

    @Test func pesoStimatoVicino() async throws {
        let p = PostaFinta(adesso: oggi), s = Spoglio(p, adesso: oggi)
        for m in try await s.mittenti(.pubblicita).prefix(5) {
            let f = try await s.affina(m, letture: 12); var vero: Int64 = 0; for id in m.messaggi { vero += await p.messaggio(id)!.byte }
            #expect(abs(Double(f.byte) / Double(vero) - 1) < 0.35, "\(m.mittente.titolo): \(f.byte) invece di \(vero)"); #expect(f.campione.count == 13); #expect(!f.esatto)
        }
    }

    @Test func unMucchioConUnEstraneoSiRiduceAiLetti() async throws {
        let p = PostaFinta(adesso: oggi), s = Spoglio(p, adesso: oggi), g = try await s.mittenti(.pubblicita)
        var m = g[0]; m.messaggi = [m.messaggi[0]] + g[1].messaggi.prefix(20); m.campione = [await p.messaggio(m.messaggi[0])!]
        let f = try await s.affina(m); #expect(f.messaggi == f.campione.map(\.id)); #expect(f.campione.allSatisfy { $0.mittente == m.mittente })
    }

    @Test func codiciEPesanti() async throws {
        let p = PostaFinta(adesso: oggi), s = Spoglio(p, adesso: oggi), c = try await s.singoli(.codici), a = try await s.singoli(.pesanti)
        #expect(c.count == 34); #expect(!c.contains { $0.oggetto.contains("recovery") || $0.oggetto.contains("sconto") || $0.oggetto.contains("119220") })
        #expect(a.map(\.mittente!.nome) == ["Tipografia Moderna", "Agenzia Tetto", "Scuola di Vela"])
    }

    @Test func oggettiDeiCodici() {
        for t in ["Il tuo codice di verifica è 482913", "G-551204 è il tuo codice", "Your one-time code", "482913 is your login code", "OTP 5512 per il pagamento"] { #expect(Spoglio.codice(t), "\(t)") }
        for t in ["Codice sconto 2025 dentro", "Your recovery codes", "Codice fiscale 1234", "Code review 20251", "Codice cliente 445566", "Verifica il tuo indirizzo", "Codice prenotazione 445566", "Fattura 20251"] { #expect(!Spoglio.codice(t), "\(t)") }
    }

    @Test func primaDiCestinareRicontrolla() async throws {
        let p = PostaFinta(adesso: oggi), s = Spoglio(p, adesso: oggi), m = try await s.mittenti(.pubblicita)[0], salvo = m.messaggi[3]
        await p.segna(salvo, "STARRED")
        let via = try await s.daCestinare(m); #expect(via.count == m.messaggi.count - 1); #expect(!via.contains(salvo))
        try await p.cestina(via); #expect(await p.nelCestino == Set(via)); #expect(try await s.daCestinare(m).isEmpty)
        try await p.ripristina(via); #expect(await p.nelCestino.isEmpty)
        let c = try await s.singoli(.codici); await p.segna(c[0].id, "Label_2"); #expect(try await s.daCestinare(c, .codici) == c.dropFirst().map(\.id))
    }

    @Test func senzaReteSiFerma() async {
        struct Rotta: Cassetta {
            func indirizzo() async throws -> String { "" }
            func elenco(_ f: Filtro, pagina: String?) async throws -> (ids: [String], prossima: String?) { (["a", "b"], nil) }
            func leggi(_ id: String) async throws -> Messaggio { throw Guasto.accesso }
            func haScritto(a m: Mittente) async throws -> Bool { false }
            func cestina(_ ids: [String]) async throws {}
            func ripristina(_ ids: [String]) async throws {}
        }
        await #expect(throws: Guasto.accesso) { try await Spoglio(Rotta(), adesso: oggi).mittenti(.pubblicita) }
        await #expect(throws: Guasto.accesso) { try await Spoglio(Rotta(), adesso: oggi).daCestinare([Messaggio(id: "a", mittente: nil, oggetto: "", data: oggi, byte: 1)], .codici) }
    }
}

@Suite struct ProveGoogle {
    @Test func elencoELettura() async throws {
        let t = Finto([json(#"{"messages":[{"id":"1"},{"id":"2"}],"nextPageToken":"p2"}"#), json(#"{"id":"1","labelIds":["INBOX","CATEGORY_PROMOTIONS"],"internalDate":"1700000000000","sizeEstimate":51234,"payload":{"headers":[{"name":"FROM","value":"Bottega <a+b@c.example>"},{"name":"Subject","value":"=?UTF-8?Q?Met=C3=A0?=\r\n prezzo"}]}}"#)]), g = Gmail(cliente(t))
        let e = try await g.elenco(Filtro(.pubblicita, da: Mittente(nome: "", indirizzo: "a+b@c.example")), pagina: nil); #expect(e.ids == ["1", "2"]); #expect(e.prossima == "p2")
        let m = try await g.leggi("1"); #expect(m.oggetto == "Metà prezzo"); #expect(m.byte == 51_234); #expect(m.mittente?.indirizzo == "a+b@c.example"); #expect(m.data == Date(timeIntervalSince1970: 1_700_000_000))
        let v = await t.viste
        #expect(v[0].indirizzo.absoluteString.contains("from%3Aa%2Bb%40c.example"), "il + diventerebbe uno spazio"); #expect(v[1].indirizzo.absoluteString.contains("format=metadata"))
        #expect(v.allSatisfy { $0.metodo == "GET" })
    }
    @Test func cestinoAMille() async throws {
        let t = Finto([json("", 204)]), g = Gmail(cliente(t)); try await g.cestina((0..<2_300).map(String.init)); let v = await t.viste
        #expect(v.count == 3); #expect(v.allSatisfy { $0.metodo == "POST" && $0.indirizzo.path.hasSuffix("/messages/batchModify") })
        let c = try JSONSerialization.jsonObject(with: v[2].corpo!) as! [String: Any]; #expect((c["ids"] as! [String]).count == 300); #expect(c["addLabelIds"] as! [String] == ["TRASH"]); #expect(c["removeLabelIds"] == nil)
    }
    @Test func rallentaERiprova() async throws {
        let lento = json(#"{"error":{"code":403,"message":"x","errors":[{"reason":"userRateLimitExceeded"}]}}"#, 403)
        let t = Finto([lento, json("", 503), json(#"{"emailAddress":"io@posta.example"}"#)]); #expect(try await Gmail(cliente(t)).indirizzo() == "io@posta.example"); #expect(await t.viste.count == 3)
        await #expect(throws: Guasto.troppeRichieste) { try await Gmail(cliente(Finto([lento]))).indirizzo() }
    }
    @Test func errori() async {
        func prova(_ r: Risposta, _ g: Guasto) async { await #expect(throws: g) { try await Gmail(cliente(Finto([r]))).indirizzo() } }
        await prova(json("{}", 401), .accesso); await prova(json("no"), .illeggibile("profile, 200, 2 byte")); await prova(json(#"{"error":{"message":"Request had insufficient authentication scopes.","status":"PERMISSION_DENIED"}}"#, 403), .permesso)
        await prova(json(#"{"error":{"message":"Gmail API has not been used in project 1 before","errors":[{"reason":"accessNotConfigured"}]}}"#, 403), .spento)
    }
    @Test func ritmoSottoIlLimite() async throws {
        final class Orologio: @unchecked Sendable { var t = oggi; var dormito = 0.0 }
        let o = Orologio(), r = Ritmo(alMinuto: 100, ora: { o.t }, dormi: { o.t += $0; o.dormito += $0 })
        for _ in 0..<5 { try await r.spendi(20) }; #expect(o.dormito == 0); try await r.spendi(20); #expect(abs(o.dormito - 60) < 0.2)
        // Una spesa più grande del limite passa comunque, da sola.
        try await r.spendi(500); #expect(await r.totale == 620)
    }

    private let a = Accesso(" 1234-abc9.apps.googleusercontent.com\n")!
    @Test func accesso() throws {
        #expect(Accesso("ciao") == nil); #expect(Accesso("1234-abc.apps.googleusercontent.com.evil.example") == nil); #expect(Accesso("") == nil)
        let p = a.pagina(ambito: Accesso.posta, sfida: "SF", stato: "ST").absoluteString
        #expect(p.hasPrefix("https://accounts.google.com/o/oauth2/v2/auth?client_id=1234-abc9.apps.googleusercontent.com&redirect_uri=com.googleusercontent.apps.1234-abc9%3A%2Foauth2redirect&response_type=code")); #expect(p.contains("code_challenge_method=S256"))
        func torna(_ s: String) throws -> String { try a.codice(da: URL(string: a.schema + ":/oauth2redirect?" + s)!, stato: "ST") }
        #expect(try torna("state=ST&code=4%2Fabc") == "4/abc")
        #expect(throws: Guasto.incomprensibile) { try torna("state=altro&code=1") }; #expect(throws: Guasto.annullato) { try torna("state=ST&error=access_denied") }
        #expect(throws: Guasto.incomprensibile) { try a.codice(da: URL(string: "largo:/oauth2redirect?state=ST&code=1")!, stato: "ST") }
        let c = String(decoding: a.scambia(codice: "4/a", verifica: "V").corpo!, as: UTF8.self); #expect(c.contains("code=4%2Fa&code_verifier=V&grant_type=authorization_code")); #expect(!c.contains("secret"))
        // L'esempio della RFC 7636.
        #expect(Accesso.base64url(Data([19, 211, 30, 150, 26, 26, 216, 236, 47, 22, 177, 12, 76, 152, 46, 8, 118, 168, 120, 173, 109, 241, 68, 86, 110, 225, 137, 74, 203, 112, 249, 195])) == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }
    @Test func gettoni() throws {
        let g = try Gettoni.leggi(json(#"{"access_token":"A","expires_in":3599,"refresh_token":"R","scope":"https://www.googleapis.com/auth/gmail.modify"}"#), ambito: Accesso.posta, ora: oggi)
        #expect(g.valido(oggi)); #expect(!g.valido(oggi.addingTimeInterval(3_560))); #expect(g.rinnovo == "R")
        #expect(try Gettoni.leggi(json(#"{"access_token":"B","expires_in":3599}"#), ambito: Accesso.posta, ora: oggi, prima: g).rinnovo == "R")
        #expect(throws: Guasto.permesso) { try Gettoni.leggi(json(#"{"access_token":"A","refresh_token":"R","scope":"openid"}"#), ambito: Accesso.posta, ora: oggi) }
        #expect(throws: Guasto.accesso) { try Gettoni.leggi(json(#"{"error":"invalid_grant"}"#, 400), ambito: Accesso.posta, ora: oggi, prima: g) }
    }
}

/// Una casella che risponde come Gmail vera, testo per testo: quando una ricerca non trova niente arriva un 204 senza corpo, non un elenco vuoto.
private actor GmailFinta: Trasporto {
    let quante: Int, mittenti: Int
    private(set) var vuote = 0, senzaRete = 0
    /// Ogni quante richieste cade la rete, e per quante volte di fila.
    let cade: (ogni: Int, volte: Int)?
    private var fatte = 0, giu = 0
    init(quante: Int, mittenti: Int, cade: (ogni: Int, volte: Int)? = nil) { self.quante = quante; self.mittenti = mittenti; self.cade = cade }
    /// Pochi mittenti mandano quasi tutto, come nelle caselle vere.
    private func chi(_ i: Int) -> Int { let x = Double((i &* 7_919) % quante) / Double(quante); return Int(x * x * x * Double(mittenti)) }
    func manda(_ r: Richiesta) async throws -> Risposta {
        if let cade { if giu > 0 { giu -= 1; senzaRete += 1; throw Guasto.senzaRete }; fatte += 1; if fatte % cade.ogni == 0 { giu = cade.volte - 1; senzaRete += 1; throw Guasto.senzaRete } }
        let v = URLComponents(url: r.indirizzo, resolvingAgainstBaseURL: false)!.queryItems ?? [], q = v.first { $0.name == "q" }?.value
        guard let q else {
            let i = Int(r.indirizzo.lastPathComponent)!
            return json(#"{"id":"\#(i)","labelIds":["CATEGORY_PROMOTIONS"],"internalDate":"1600000000000","sizeEstimate":\#(40_000 + chi(i)),"payload":{"headers":[{"name":"Subject"},{"name":"From","value":"N\#(chi(i)) <n\#(chi(i))@posta.example>"}]}}"#)
        }
        let da = Int(v.first { $0.name == "pageToken" }?.value ?? "0")!, quanti = Int(v.first { $0.name == "maxResults" }!.value!)!
        let trovate: [Int]
        if q.hasPrefix("in:sent") { trovate = q == "in:sent to:n3@posta.example" ? [quante + 1] : [] }
        else if let m = q.matches(#"from:n(\d+)@"#).first { let n = Int(m[1])!; trovate = (0..<quante).filter { chi($0) == n } }
        else { trovate = Array(0..<quante) }
        if trovate.isEmpty { vuote += 1; return Risposta(stato: 204) }
        let fine = min(trovate.count, da + quanti), ids = trovate[da..<fine].map { #"{"id":"\#($0)"}"# }.joined(separator: ",")
        return json(#"{"messages":[\#(ids)]\#(fine < trovate.count ? #","nextPageToken":"\#(fine)""# : "")}"#)
    }
    func mittente(_ i: Int) -> Int { chi(i) }
}

@Suite struct ProveGmailVera {
    @Test func ventiduemilaMail() async throws {
        let t = GmailFinta(quante: 22_000, mittenti: 300), s = Spoglio(Gmail(Cliente(t, ritmo: Ritmo(alMinuto: 100_000_000), dormi: { _ in })), adesso: oggi)
        let g = try await s.mittenti(.pubblicita)
        #expect(await t.vuote > 250, "le ricerche senza risultati non sono mai capitate")
        // Tutte divise, tranne quelle della persona a cui hai scritto.
        var persona = 0; for i in 0..<22_000 where await t.mittente(i) == 3 { persona += 1 }
        #expect(persona > 0); #expect(g.reduce(0) { $0 + $1.messaggi.count } == 22_000 - persona); #expect(!g.contains { $0.mittente.indirizzo == "n3@posta.example" })
        for m in g.prefix(5) { for id in m.messaggi { #expect("n\(await t.mittente(Int(id)!))@posta.example" == m.mittente.indirizzo) } }
    }
    @Test func laReteCheVaEVieneNonFermaTutto() async throws {
        func spoglio(_ t: GmailFinta) -> Spoglio { Spoglio(Gmail(Cliente(t, ritmo: Ritmo(alMinuto: 100_000_000), dormi: { _ in })), adesso: oggi) }
        let t = GmailFinta(quante: 2_000, mittenti: 40, cade: (25, 2)); #expect(try await !spoglio(t).mittenti(.pubblicita).isEmpty); #expect(await t.senzaRete > 4)
        // Se la rete non torna, invece, ci si ferma e lo si dice.
        await #expect(throws: Guasto.senzaRete) { try await spoglio(GmailFinta(quante: 2_000, mittenti: 40, cade: (25, 100))).mittenti(.pubblicita) }
    }
    /// Una mail strana si salta; un accesso che non si rinnova no, altrimenti sembrerebbero tutte strane.
    @Test func siSaltaLaMailNonLAccesso() async throws {
        struct Cassa: Cassetta {
            let guasto: Guasto
            func indirizzo() async throws -> String { "" }
            func elenco(_ f: Filtro, pagina: String?) async throws -> (ids: [String], prossima: String?) { (["a", "b"], nil) }
            func leggi(_ id: String) async throws -> Messaggio { throw guasto }
            func haScritto(a m: Mittente) async throws -> Bool { false }
            func cestina(_ ids: [String]) async throws {}
            func ripristina(_ ids: [String]) async throws {}
        }
        #expect(try await Spoglio(Cassa(guasto: .illeggibile("x")), adesso: oggi).mittenti(.pubblicita).isEmpty)
        await #expect(throws: Guasto.incomprensibile) { try await Spoglio(Cassa(guasto: .incomprensibile), adesso: oggi).mittenti(.pubblicita) }
    }
    @Test func senzaCorpoNonVuolDireTutto() async throws {
        let vuota = Risposta(stato: 204)
        let e = try await Gmail(cliente(Finto([vuota]))).elenco(Filtro(.codici), pagina: nil); #expect(e.ids.isEmpty); #expect(e.prossima == nil)
        let d = try await Drive(cliente(Finto([vuota]))).elenco(pagina: nil); #expect(d.file.isEmpty); #expect(d.prossima == nil)
        let anna = Mittente(nome: "", indirizzo: "anna@esempio.example")
        for nessuno in [vuota, json("{}"), json(#"{"resultSizeEstimate":0}"#)] { #expect(try await !Gmail(cliente(Finto([nessuno]))).haScritto(a: anna)) }
        // Un 200 senza corpo non è un "mai scritto": nel dubbio ci si ferma, non si propone la posta di una persona.
        await #expect(throws: Guasto.illeggibile("messages, 200, 0 byte")) { try await Gmail(cliente(Finto([json("")]))).haScritto(a: anna) }
        // Dove una risposta serve davvero, il silenzio resta un errore.
        await #expect(throws: Guasto.self) { try await Gmail(cliente(Finto([vuota]))).indirizzo() }; await #expect(throws: Guasto.self) { try await Gmail(cliente(Finto([vuota]))).leggi("1") }; await #expect(throws: Guasto.self) { try await Drive(cliente(Finto([vuota]))).spazio() }
    }
}

@Suite struct ProveDrive {
    @Test func propone() async throws {
        let p = try await Pulizia.leggi(DriveFinto(adesso: oggi), adesso: oggi)
        #expect(p.doppi.map { $0.map(\.id) } == [["d5", "d6", "d7"], ["d8", "d9"]]); #expect(p.grandi.map(\.id) == ["d3", "d1", "d2", "d4"]); #expect(p.fermi.map(\.id) == ["d11", "d10"])
        let tutti = p.doppi.flatMap { $0 } + p.grandi + p.fermi; #expect(!tutti.contains { $0.id.hasPrefix("x") }); #expect(Set(tutti.map(\.id)).count == tutti.count)
    }
    @Test func copieCheServonoRestano() {
        func f(_ id: String, _ g: Double, stella: Bool = false, condiviso: Bool = false, byte: Int64 = 9_000_000) -> FileDrive { FileDrive(id: id, nome: id, byte: byte, impronta: "k", creato: oggi.addingTimeInterval(-g * 86_400), modificato: oggi, condiviso: condiviso, speciale: stella) }
        #expect(Pulizia([f("vecchio", 90), f("stella", 10, stella: true), f("altro", 5)], adesso: oggi).doppi.map { $0.map(\.id) } == [["stella", "vecchio", "altro"]])
        #expect(Pulizia([f("a", 90, stella: true), f("b", 10, condiviso: true)], adesso: oggi).doppi.isEmpty)
        // Stessa impronta ma peso diverso: nel dubbio non sono uguali.
        #expect(Pulizia([f("a", 9), f("b", 8, byte: 9_000_001)], adesso: oggi).doppi.isEmpty)
    }
    @Test func leggeIDatiDiGoogle() async throws {
        let t = Finto([json(#"{"files":[{"id":"1","name":"a.pdf","mimeType":"application/pdf","quotaBytesUsed":"5000000000","md5Checksum":"m","createdTime":"2024-03-01T10:20:30.123Z","modifiedTime":"2024-03-02T10:20:30Z","ownedByMe":true,"capabilities":{"canTrash":true},"shared":false,"starred":false,"webViewLink":"https://drive.google.com/x"},{"id":"2","name":"senza data","mimeType":"x"}]}"#), json(#"{"storageQuota":{"limit":"16106127360","usage":"900","usageInDrive":"800","usageInDriveTrash":"7"}}"#), json("{}")]), d = Drive(cliente(t))
        let e = try await d.elenco(pagina: nil); #expect(e.file.count == 1); #expect(e.file[0].byte == 5_000_000_000); #expect(e.file[0].visto == nil); #expect(e.file[0].impronta == "m"); #expect(e.file[0].creato == Date(timeIntervalSince1970: 1_709_288_430))
        #expect(try await d.spazio() == SpazioDrive(totale: 16_106_127_360, usato: 900, drive: 800, cestino: 7))
        try await d.cestina("1/2"); let r = await t.viste[2]; #expect(r.metodo == "PATCH"); #expect(r.corpo == Data(#"{"trashed":true}"#.utf8)); #expect(r.indirizzo.absoluteString.contains("/files/1%2F2?")); #expect(await t.viste.allSatisfy { $0.metodo != "DELETE" })
    }
    @Test func soloSuICloud() {
        func d(_ n: String, _ s: Documento.Nuvola, _ g: Double, _ mb: Int64 = 80) -> Documento { Documento(percorso: n, nome: n, byte: mb * 1_000_000, modificato: oggi.addingTimeInterval(-g * 86_400), nuvola: s) }
        #expect(Documenti.daLasciareSuICloud([d("si", .caricato, 200), d("recente", .caricato, 9), d("in attesa", .inAttesa, 200), d("gia via", .soloLi, 200), d("locale", .no, 200), d("piccolo", .caricato, 200, 1)], adesso: oggi).map(\.nome) == ["si"])
    }
}

@Suite struct ProveScrutinio {
    private func pieno() async throws -> Scrutinio {
        let s = Spoglio(PostaFinta(adesso: oggi), adesso: oggi); var x = Scrutinio()
        x.metti(Scrutinio.posta(pubblicita: try await s.mittenti(.pubblicita), avvisi: try await s.mittenti(.avvisi), codici: try await s.singoli(.codici), pesanti: try await s.singoli(.pesanti))); return x
    }
    @Test func segnaEAnnulla() async throws {
        var x = try await pieno(); let v = x.daVedere, a = v[0], b = v[1]
        #expect(x.sezioni.map(\.titolo) == ["Pubblicità e notifiche", "Codici usa e getta", "Allegati pesanti", "Avvisi di più di un anno fa"]); #expect(v.count == Set(v.map(\.id)).count); #expect(x.fatto == 0)
        x.decidi(a.id, .elimina); x.decidi(b.id, .tieni); #expect(x.scelti == [a]); #expect(!x.daVedere.contains(b)); #expect(x.fatto > 0)
        x.decidi(a.id, .tieni); #expect(x.scelti.isEmpty)
        let u = x.annulla(); #expect(u?.id == a.id); #expect(u?.era == .tieni); #expect(x.scelti == [a]); x.annulla(); #expect(x.daVedere.first == b); x.annulla(); #expect(!x.annullabile); #expect(x.annulla() == nil); #expect(x.daVedere == v)
    }
    @Test func leScelteResistonoAllaLettura() async throws {
        var x = try await pieno(); let a = x.daVedere[0]; x.decidi(a.id, .elimina); x.metti(x.sezioni); #expect(x.scelti == [a])
        x.togli([a.id]); #expect(x.scelti.isEmpty); #expect(!x.tutti.contains(a)); #expect(!x.annullabile)
    }
    /// Quello che è stato letto si ritrova uguale dopo che iOS ha chiuso l'app, scelte comprese.
    @Test func siRitrova() async throws {
        struct Letto: Codable { var sezioni: [SezioneMucchi], scelte: [String: Scelta] }
        var x = try await pieno(); let a = x.daVedere[0], b = x.daVedere[1]; x.decidi(a.id, .elimina); x.decidi(b.id, .tieni)
        let y = try JSONDecoder().decode(Letto.self, from: JSONEncoder().encode(Letto(sezioni: x.sezioni, scelte: x.scelte)))
        var z = Scrutinio(sezioni: y.sezioni, scelte: y.scelte)
        #expect(z.sezioni == x.sezioni); #expect(z.scelti == [a]); #expect(!z.daVedere.contains(b)); #expect(!z.annullabile)
        z.decidi(a.id, .nessuna); #expect(z.scelti.isEmpty)
    }
    @Test func soloGoogleChiudeLAccesso() {
        // Senza rete, con l'iPhone bloccato o con Google occupato si riprova: l'accesso c'è ancora.
        for g in [Guasto.senzaRete, .bloccato, .troppeRichieste, .server(503)] { #expect(g.temporaneo); #expect(g != .accesso) }
        for g in [Guasto.accesso, .permesso, .spento, .server(401)] { #expect(!g.temporaneo) }
    }
    @Test func testi() {
        func m(_ i: Int, _ a: Int) -> Messaggio { Messaggio(id: "\(i)", mittente: Mittente(nome: "Lampo", indirizzo: "a@b.example"), oggetto: i % 2 == 0 ? "Saldi" : "SALDI", data: giorno(a, 5, 5), byte: 1_000_000) }
        let g = Mucchio(.mittente(Mazzetto(mittente: Mittente(nome: "Lampo", indirizzo: "a@b.example"), cesto: .pubblicita, messaggi: (0..<40).map(String.init), campione: [m(0, 2025), m(1, 2022)])))
        #expect(g.sotto(roma) == "40 mail, dal 2022 al 2025"); #expect(g.peso == "circa 40 MB"); #expect(g.esempi == ["Saldi"])
        let f = FileDrive(id: "1", nome: "a.zip", byte: 5, creato: giorno(2020, 1, 1), modificato: giorno(2020, 1, 1), condiviso: true); #expect(Mucchio(.file(f)).sotto(roma) == "Mai aperto, del 2020, condiviso: sparisce anche per gli altri")
        #expect(Mucchio(.copie([f, f, f])).quanti == 2); #expect(Mucchio(.copie([f, f, f])).byte == 10); #expect(Mucchio(.copie([f, f])).sotto(roma) == "1 copia in più")
    }
}
