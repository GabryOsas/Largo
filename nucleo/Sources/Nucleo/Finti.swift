#if DEBUG
import Foundation

/// Servizi finti per le prove: nessuna prova tocca mai la posta o i file veri. Nella versione da installare non ci sono.
/// Mittenti, oggetti e nomi sono inventati.
public actor PostaFinta: Cassetta {
    struct Lettera { var m: Messaggio, categoria: String, acquisto = false }
    private var lettere: [String: Lettera] = [:]
    private var ordine: [String] = []
    private var cestinate = Set<String>()
    private let scritto: Set<String>
    private let adesso: Date
    /// Quanto sarebbe costato con Gmail vera.
    public private(set) var unita = 0
    public private(set) var letti = 0
    /// Attesa finta per ogni richiesta, per vedere l'avanzamento nelle schermate.
    private let lentezza: Double

    public init(adesso: Date = Date(), quante: Double = 1, lentezza: Double = 0) {
        self.adesso = adesso; self.lentezza = lentezza
        var c = Caso(seme: 11), n = 0, tutte: [String: Lettera] = [:], fila: [(String, Date)] = []
        func metti(_ chi: String, _ dove: String, _ oggetti: [String], _ copie: Int, kb: ClosedRange<Int>, categoria: String, giorni: ClosedRange<Int>, etichette: Set<String> = [], iscrizione: Iscrizione = .nessuna, acquisto: Bool = false) {
            for k in 0..<max(1, copie) {
                let id = "m\(n)", d = adesso.addingTimeInterval(-Double(Int.random(in: giorni, using: &c)) * 86_400 - Double.random(in: 0..<80_000, using: &c)); n += 1
                tutte[id] = Lettera(m: Messaggio(id: id, mittente: Mittente(nome: chi, indirizzo: dove), oggetto: oggetti[k % oggetti.count], data: d, byte: Int64(Int.random(in: kb, using: &c)) * 1_000, etichette: etichette, iscrizione: iscrizione), categoria: categoria, acquisto: acquisto)
                fila.append((id, d))
            }
        }
        func q(_ x: Int) -> Int { Int(Double(x) * quante) }
        func via(_ s: String, uno: Bool = true) -> Iscrizione { let u = URL(string: "https://\(s)/via")!; return uno ? .unTocco(u) : .pagina(u) }
        metti("Bottega Lampo", "offerte@bottegalampo.example", ["Solo oggi, tutto a metà", "Ultime ore per il carrello", "Le scarpe che hai guardato", "Saldi di mezza stagione"], q(412), kb: 60...240, categoria: "promotions", giorni: 35...1_400, iscrizione: via("bottegalampo.example"))
        metti("Volabasso", "news@volabasso.example", ["Lisbona da 29 euro", "Il weekend che non avevi previsto", "Ponte di primavera: ultimi posti"], q(236), kb: 90...420, categoria: "promotions", giorni: 40...1_200, iscrizione: via("volabasso.example"))
        metti("Piazza", "notifiche@piazza.example", ["Hai 4 notifiche nuove", "Qualcuno ha commentato la tua foto", "Persone che forse conosci"], q(604), kb: 12...48, categoria: "social", giorni: 31...1_000, iscrizione: via("piazza.example", uno: false))
        metti("Il Punto del Mattino", "redazione@puntomattino.example", ["Il Punto di lunedì", "Il Punto di giovedì", "Cinque cose da sapere"], q(318), kb: 70...130, categoria: "promotions", giorni: 32...900, iscrizione: via("puntomattino.example"))
        metti("Palestra Quadrato", "info@palestraquadrato.example", ["Torna ad allenarti", "Corso nuovo il martedì"], q(74), kb: 200...900, categoria: "promotions", giorni: 60...800, iscrizione: via("palestraquadrato.example", uno: false))
        metti("Forum Biciclette", "digest@forumbici.example", ["Riepilogo settimanale", "12 risposte alla discussione"], q(131), kb: 20...60, categoria: "forums", giorni: 33...1_500)
        metti("Libreria del Corso", "novita@libreriadelcorso.example", ["In vetrina a maggio", "Firma copie sabato"], q(52), kb: 150...380, categoria: "promotions", giorni: 45...700, iscrizione: via("libreriadelcorso.example"))
        for i in 0..<q(14) { metti("Negozio \(i + 1)", "ciao@negozio\(i + 1).example", ["Grazie per esserti iscritto", "Un regalo per te"], 2 + i % 7, kb: 30...160, categoria: "promotions", giorni: 40...1_300) }
        metti("Corriere Verde", "avvisi@corriereverde.example", ["Il tuo pacco è in viaggio", "Pacco consegnato"], q(96), kb: 25...60, categoria: "updates", giorni: 380...1_600)
        metti("Parcheggi Città", "noreply@parcheggi.example", ["Sosta terminata", "Riepilogo sosta"], q(58), kb: 15...40, categoria: "updates", giorni: 370...1_200)
        // Qui comincia quello che non deve comparire mai.
        metti("Parcheggi Città", "noreply@parcheggi.example", ["Sosta terminata"], 9, kb: 15...40, categoria: "updates", giorni: 5...300)
        metti("Bottega Lampo", "offerte@bottegalampo.example", ["Il tuo ordine"], 6, kb: 60...90, categoria: "promotions", giorni: 60...400, etichette: ["IMPORTANT"])
        metti("Volabasso", "news@volabasso.example", ["Carta d'imbarco"], 4, kb: 60...90, categoria: "promotions", giorni: 60...400, etichette: ["STARRED"])
        metti("Libreria del Corso", "novita@libreriadelcorso.example", ["Ricevuta"], 3, kb: 60...90, categoria: "promotions", giorni: 60...400, etichette: ["Label_7"])
        metti("Bottega Lampo", "offerte@bottegalampo.example", ["Solo oggi"], 8, kb: 60...90, categoria: "promotions", giorni: 0...28)
        metti("Anna Esempio", "anna@esempio.example", ["Foto della gita"], 12, kb: 200...900, categoria: "promotions", giorni: 60...400)
        metti("Banca di Prova", "conto@bancadiprova.example", ["Estratto conto"], 20, kb: 80...120, categoria: "updates", giorni: 400...900, acquisto: true)
        // Codici: solo quelli veri e passati.
        metti("Piazza", "sicurezza@piazza.example", ["Il tuo codice di verifica è 482913", "551204 è il tuo codice di accesso"], q(23), kb: 9...20, categoria: "updates", giorni: 3...700)
        metti("Cloud Sereno", "account@cloudsereno.example", ["Your verification code", "Your login code: 774120"], q(11), kb: 9...20, categoria: "updates", giorni: 4...500)
        metti("Cloud Sereno", "account@cloudsereno.example", ["Your recovery code"], 1, kb: 9...20, categoria: "updates", giorni: 90...100)
        metti("Bottega Lampo", "offerte@bottegalampo.example", ["Codice sconto 2025 dentro"], 1, kb: 9...20, categoria: "promotions", giorni: 90...100)
        metti("Piazza", "sicurezza@piazza.example", ["Il tuo codice di verifica è 119220"], 1, kb: 9...20, categoria: "updates", giorni: 0...0)
        // Allegati pesanti.
        metti("Tipografia Moderna", "preventivi@tipografiamoderna.example", ["Bozza locandina, seconda versione"], 1, kb: 23_400...23_400, categoria: "primary", giorni: 210...210)
        metti("Agenzia Tetto", "annunci@agenziatetto.example", ["Planimetrie in alta risoluzione"], 1, kb: 17_900...17_900, categoria: "primary", giorni: 540...540)
        metti("Scuola di Vela", "segreteria@scuolavela.example", ["Dispensa del corso"], 1, kb: 11_200...11_200, categoria: "primary", giorni: 800...800)
        metti("Anna Esempio", "anna@esempio.example", ["Video del compleanno"], 1, kb: 24_100...24_100, categoria: "primary", giorni: 300...300)
        metti("Notaio di Prova", "studio@notaio.example", ["Atto firmato"], 1, kb: 9_800...9_800, categoria: "primary", giorni: 500...500, etichette: ["IMPORTANT"])
        lettere = tutte; ordine = fila.sorted { $0.1 > $1.1 }.map(\.0); scritto = ["anna@esempio.example"]
    }

    public var quante: Int { ordine.count }
    public var nelCestino: Set<String> { cestinate }
    public func messaggio(_ id: String) -> Messaggio? { lettere[id]?.m }
    /// Per le prove: la stella si può mettere anche mentre Largo sta lavorando.
    public func segna(_ id: String, _ etichetta: String) { lettere[id]?.m.etichette.insert(etichetta) }

    private func spendi(_ n: Int) async throws { unita += n; if lentezza > 0 { try await Task.sleep(nanoseconds: UInt64(lentezza * 1e9)) } }

    /// Capisce le parole della ricerca come farebbe Gmail: se dal testo sparisse una protezione, le prove se ne accorgerebbero.
    private func cerca(_ q: String) -> [String] {
        let t = q.replacingOccurrences(of: #"\{[^}]*\}|subject:\([^)]*\)"#, with: "", options: .regularExpression).split(separator: " ").map(String.init)
        let categorie = q.matches(#"\{([^}]*)\}"#).first.map { Set($0[1].split(separator: " ").map { String($0.dropFirst(9)) }) }, oggetto = q.matches(#"subject:\(([^)]*)\)"#).first.map { $0[1].components(separatedBy: " OR ") }
        let regole: [(Lettera) -> Bool] = t.map { x in
            switch x {
            case "-is:important": { !$0.m.etichette.contains("IMPORTANT") }
            case "-is:starred": { !$0.m.etichette.contains("STARRED") }
            case "has:nouserlabels": { !$0.m.etichette.contains { $0.hasPrefix("Label_") } }
            case "-in:sent": { !$0.m.etichette.contains("SENT") }
            case "-in:drafts": { !$0.m.etichette.contains("DRAFT") }
            case "-in:chats": { !$0.m.etichette.contains("CHAT") }
            case "-category:purchases": { !$0.acquisto }
            case "-category:reservations": { _ in true }
            case "larger:5M": { $0.m.byte > 5_242_880 }
            case let x where x.hasPrefix("category:"): { [c = String(x.dropFirst(9))] in $0.categoria == c }
            case let x where x.hasPrefix("older_than:"): { [d = adesso.addingTimeInterval(-(Double(x.dropFirst(11).dropLast()) ?? 0) * 86_400)] in $0.m.data < d }
            case let x where x.hasPrefix("from:"): { [a = String(x.dropFirst(5))] in $0.m.mittente?.indirizzo == a }
            default: { _ in false }
            }
        }
        return ordine.filter { id in
            guard !cestinate.contains(id), let l = lettere[id], regole.allSatisfy({ $0(l) }), categorie?.contains(l.categoria) ?? true else { return false }
            guard let oggetto else { return true }
            let p = Set(Testo.parole(Testo.liscio(l.m.oggetto))); return oggetto.contains(where: p.contains)
        }
    }

    public func indirizzo() async throws -> String { try await spendi(1); return "prova@posta.example" }
    public func elenco(_ f: Filtro, pagina: String?) async throws -> (ids: [String], prossima: String?) {
        try await spendi(5)
        let tutti = cerca(f.testo), da = pagina.flatMap { Int($0) } ?? 0, a = min(tutti.count, da + 500)
        return (Array(tutti[min(da, a)..<a]), a < tutti.count ? "\(a)" : nil)
    }
    public func leggi(_ id: String) async throws -> Messaggio { try await spendi(20); letti += 1; guard let l = lettere[id] else { throw Guasto.assente }; return l.m }
    public func haScritto(a m: Mittente) async throws -> Bool { try await spendi(5); return scritto.contains(m.indirizzo) }
    public func cestina(_ ids: [String]) async throws { try await spendi(50 * max(1, (ids.count + 999) / 1_000)); cestinate.formUnion(ids) }
    public func ripristina(_ ids: [String]) async throws { try await spendi(50); cestinate.subtract(ids) }
}

public actor DriveFinto: Deposito {
    private var file: [FileDrive] = []
    public private(set) var cestinati = Set<String>()
    private let lentezza: Double
    public init(adesso: Date = Date(), lentezza: Double = 0) {
        self.lentezza = lentezza
        func g(_ n: Double) -> Date { adesso.addingTimeInterval(-n * 86_400) }
        file = [
            FileDrive(id: "d1", nome: "Montaggio vacanze.mov", tipo: "video/quicktime", byte: 1_840_000_000, impronta: "a1", creato: g(700), modificato: g(700), visto: g(640)),
            FileDrive(id: "d2", nome: "Registrazione lezione 4.mp4", tipo: "video/mp4", byte: 612_000_000, impronta: "a2", creato: g(420), modificato: g(420)),
            FileDrive(id: "d3", nome: "Backup telefono vecchio.zip", tipo: "application/zip", byte: 2_310_000_000, impronta: "a3", creato: g(1_300), modificato: g(1_300)),
            FileDrive(id: "d4", nome: "Progetto condiviso.psd", tipo: "image/vnd.adobe.photoshop", byte: 240_000_000, impronta: "a4", creato: g(90), modificato: g(12), visto: g(3), condiviso: true),
            FileDrive(id: "d5", nome: "Dispense.pdf", byte: 48_000_000, impronta: "b1", creato: g(800), modificato: g(800), visto: g(790)),
            FileDrive(id: "d6", nome: "Dispense (1).pdf", byte: 48_000_000, impronta: "b1", creato: g(620), modificato: g(620)),
            FileDrive(id: "d7", nome: "Copia di Dispense.pdf", byte: 48_000_000, impronta: "b1", creato: g(610), modificato: g(610)),
            FileDrive(id: "d8", nome: "Planimetria.png", tipo: "image/png", byte: 7_400_000, impronta: "b2", creato: g(500), modificato: g(500)),
            FileDrive(id: "d9", nome: "Planimetria copia.png", tipo: "image/png", byte: 7_400_000, impronta: "b2", creato: g(480), modificato: g(480)),
            FileDrive(id: "d10", nome: "Curriculum 2019.docx", tipo: "application/vnd.openxmlformats-officedocument.wordprocessingml.document", byte: 3_200_000, impronta: "c1", creato: g(2_300), modificato: g(2_300)),
            FileDrive(id: "d11", nome: "Scansione polizza.pdf", byte: 12_600_000, impronta: "c2", creato: g(900), modificato: g(900), visto: g(880)),
            // Quello che non deve comparire: con la stella, di altri, aperto da poco, senza peso, non cestinabile.
            FileDrive(id: "x1", nome: "Tesi definitiva.pdf", byte: 88_000_000, impronta: "z1", creato: g(900), modificato: g(900), speciale: true),
            FileDrive(id: "x2", nome: "Video del collega.mp4", tipo: "video/mp4", byte: 900_000_000, impronta: "z2", creato: g(900), modificato: g(900), mio: false),
            FileDrive(id: "x3", nome: "Contratto.pdf", byte: 4_000_000, impronta: "z3", creato: g(900), modificato: g(900), visto: g(4)),
            FileDrive(id: "x4", nome: "Appunti", tipo: "application/vnd.google-apps.document", byte: 0, creato: g(900), modificato: g(900)),
            FileDrive(id: "x5", nome: "Bloccato.zip", tipo: "application/zip", byte: 700_000_000, impronta: "z5", creato: g(900), modificato: g(900), cestinabile: false),
        ]
    }
    private func aspetta() async throws { if lentezza > 0 { try await Task.sleep(nanoseconds: UInt64(lentezza * 1e9)) } }
    public func spazio() async throws -> SpazioDrive { try await aspetta(); let c = file.filter { cestinati.contains($0.id) }.reduce(0) { $0 + $1.byte }; return SpazioDrive(totale: 15_000_000_000, usato: 12_700_000_000, drive: 6_900_000_000, cestino: c) }
    public func elenco(pagina: String?) async throws -> (file: [FileDrive], prossima: String?) {
        try await aspetta(); let vivi = file.filter { !cestinati.contains($0.id) }, da = pagina.flatMap { Int($0) } ?? 0, a = min(vivi.count, da + 6)
        return (Array(vivi[min(da, a)..<a]), a < vivi.count ? "\(a)" : nil)
    }
    public func cestina(_ id: String) async throws { try await aspetta(); guard file.contains(where: { $0.id == id }) else { throw Guasto.assente }; cestinati.insert(id) }
    public func ripristina(_ id: String) async throws { try await aspetta(); cestinati.remove(id) }
}
#endif
