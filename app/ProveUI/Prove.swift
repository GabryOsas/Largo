import XCTest

/// Prove con le dita: ogni prova apre l'app vera su una libreria vera e controlla quello che si vede.
@MainActor final class Prove: XCTestCase {
    private let app = XCUIApplication()
    private let sistema = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws { continueAfterFailure = false }

    private func apri(_ argomenti: [String] = [], daCapo: Bool = true) {
        app.launchArguments = ["-AppleLanguages", "(it)", "-AppleLocale", "it_IT"] + (daCapo ? ["-daCapo", "YES"] : []) + argomenti
        app.launch()
        XCTAssertTrue(app.buttons["scheda-Foto"].waitForExistence(timeout: 30), "la casa non compare")
    }

    private func scatta(_ nome: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = nome; a.lifetime = .keepAlways; add(a)
    }
    private func pausa(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    private func tocca(_ id: String, _ attesa: Double = 8) {
        // Solo fra i comandi: cercando fra tutti gli elementi XCTest li interroga uno a uno, e su un Mac carico si è fermato per minuti.
        let b = app.buttons[id].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: attesa), "manca \(id)"); b.tap()
    }
    private func scheda(_ n: String) { app.buttons["scheda-\(n)"].firstMatch.tap(); pausa(1.2) }
    private var contatore: String { app.buttons["contatore"].label }

    /// Trascina la carta come un dito: parte dal centro e finisce oltre la soglia.
    private func trascina(_ dx: CGFloat, _ dy: CGFloat) {
        let c = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        c.press(forDuration: 0.03, thenDragTo: c.withOffset(CGVector(dx: dx, dy: dy)), withVelocity: .fast, thenHoldForDuration: 0)
        pausa(0.5)
    }

    /// Il comando rosso. Di un gruppo se ne vanno tutte tranne quella in vista, senza domande.
    private func elimina() { app.buttons["elimina"].tap() }
    private var gruppo: Bool { let b = app.buttons["elimina"]; return b.exists && b.label.contains("resta questa") }
    /// Tutte le foto di un gruppo: sta nel menu e chiede prima.
    private func eliminaTutte() {
        app.buttons["altro"].firstMatch.tap()
        let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Elimina tutte e'")).firstMatch; XCTAssertTrue(b.waitForExistence(timeout: 5), "nel menu manca Elimina tutte"); pausa(0.4); scatta("26-gruppo-menu"); b.tap()
        XCTAssertTrue(app.buttons["domanda-si"].waitForExistence(timeout: 5), "elimina il gruppo intero senza chiedere"); pausa(0.5)
    }
    /// La cifra di un comando, senza quella della riga che lo spiega.
    private func numero(_ s: String) -> String { s.components(separatedBy: ", ")[0].filter(\.isNumber) }
    /// Il titolo e il testo dell'avviso aperto.
    private var avviso: String { ["domanda", "domanda-testo"].map { app.staticTexts[$0].firstMatch }.filter(\.exists).map(\.label).joined(separator: " | ") }
    private func capito() { app.buttons["domanda-capito"].tap(); pausa(0.8) }
    /// Una riga dietro la barra in basso per XCTest è toccabile, ma il tocco finirebbe sulla barra.
    private func libera(_ e: XCUIElement) -> Bool {
        guard e.exists, e.isHittable else { return false }
        var fondo = app.frame.maxY
        for n in ["cestino", "scheda-Spazio"] { let b = app.buttons[n].firstMatch; if b.exists { fondo = min(fondo, b.frame.minY - 12) } }
        return e.frame.midY < fondo
    }

    /// Trova un mese, anche se è più in basso, e lo apre.
    private func apriMese(_ quale: Int = 0) {
        let mesi = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mese-'"))
        if mesi.count == 0 { _ = app.buttons["recenti"].waitForExistence(timeout: 12) }
        for _ in 0..<10 where mesi.count <= quale || !libera(mesi.element(boundBy: quale)) { app.swipeUp(velocity: .slow); pausa(0.3) }
        mesi.element(boundBy: quale).tap()
        XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 8), "il mazzo non si apre"); pausa(1.2)
    }

    /// Risponde al messaggio di iOS.
    private func conferma(_ si: Bool = true) {
        let a = sistema.alerts.firstMatch
        XCTAssertTrue(a.waitForExistence(timeout: 60), "iOS non chiede conferma"); scatta("sistema-conferma")
        let b = a.buttons.allElementsBoundByIndex
        let elimina = b.first { let t = $0.label.lowercased(); return (t.contains("elimina") || t.contains("delete")) && !t.contains("non") && !t.contains("don") } ?? b.last!
        (si ? elimina : b.first { $0.label != elimina.label } ?? b[0]).tap()
    }

    /// Dopo il sì è Foto di iOS a eliminare: su un Mac carico può volerci molto più del solito.
    /// Si aspetta un minuto, come per la domanda, e si scrive quanto è servito: oltre non è lentezza, è un blocco.
    private func fotoHaFinito() {
        let da = Date(), si = app.staticTexts["fatto"].waitForExistence(timeout: 60)
        print("Tempo: Foto ha risposto dopo \(Int(Date().timeIntervalSince(da))) s, schermata finale \(si)")
        XCTAssertTrue(si, "manca la schermata finale, " + messaggio)
    }

    /// Il simulatore comprime senza il codificatore dell'iPhone, quindi il tempo dipende dal Mac.
    /// Finché la barra avanza si aspetta; ferma per un minuto e mezzo vuol dire che la compressione si è bloccata.
    private func compressioneFinita() {
        let barra = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Avanzamento'")).firstMatch, da = Date()
        var quota = "", mossa = Date()
        while !sistema.alerts.firstMatch.exists {
            let ora = barra.exists ? barra.value as? String ?? "" : "barra chiusa"
            if ora != quota { quota = ora; mossa = Date() }
            guard Date().timeIntervalSince(mossa) < 90 else { return XCTFail("la compressione è ferma, \(quota), " + messaggio) }
            pausa(3)
        }
        print("Tempo: compressione finita dopo \(Int(Date().timeIntervalSince(da))) s")
    }

    /// Che cosa sta dicendo l'app, per capire una prova fallita senza indovinare.
    private var messaggio: String {
        scatta("guasto")
        return avviso.isEmpty ? "nessun messaggio dall'app, stato \(app.state.rawValue)" : "l'app dice: " + avviso
    }

    func testCasa() {
        // Mentre carica c'è solo il titolo: nessuna riga può dire che le foto sono già state viste.
        let ferma = "/tmp/largo-attesa"; XCTAssertTrue(FileManager.default.createFile(atPath: ferma, contents: nil)); defer { try? FileManager.default.removeItem(atPath: ferma) }
        apri(["-caricaLento", "YES"]); pausa(1.5); scatta("00-casa-carica")
        XCTAssertFalse(app.buttons["recenti"].exists, "una riga prima di conoscere le foto"); XCTAssertFalse(app.buttons["caso"].exists)
        scheda("Spazio"); scatta("00-spazio-carica"); XCTAssertFalse(app.staticTexts["Niente da rivedere."].exists, "dice che non c'è niente prima di guardare")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ' 0 byte'")).count, 0, "dice quanto pesano le foto prima di contarle"); scheda("Foto")
        try? FileManager.default.removeItem(atPath: ferma)
        XCTAssertTrue(app.buttons["recenti"].waitForExistence(timeout: 40), "le foto non arrivano"); XCTAssertTrue(app.buttons["recenti"].label.contains("da vedere"), app.buttons["recenti"].label); scatta("00-casa-arriva"); app.terminate()
        apri(["-albumDiProva", "YES"]); pausa(3); scatta("01-casa")
        app.swipeUp(); pausa(1); scatta("02-casa-mesi")
        app.swipeDown(); app.swipeDown(); pausa(0.5)
        app.swipeUp(); pausa(0.5); scatta("03-casa-anni"); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); pausa(0.8)
        tocca("impostazioni"); pausa(1); scatta("04-impostazioni")
        // Le scelte sono lo stesso foglio delle domande: quella di adesso ha la spunta, un'altra si vede subito nella riga.
        let avanza = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Avanza da solo'")).firstMatch; XCTAssertTrue(avanza.label.contains("No"), avanza.label)
        avanza.tap(); XCTAssertTrue(app.buttons["Dopo 5 secondi"].waitForExistence(timeout: 5), "mancano le scelte"); XCTAssertTrue(app.buttons["No"].isSelected); pausa(0.8); scatta("04-impostazioni-scelta"); app.buttons["Dopo 5 secondi"].tap(); pausa(1); XCTAssertTrue(avanza.label.contains("5 secondi"), avanza.label)
        avanza.tap(); XCTAssertTrue(app.buttons["No"].waitForExistence(timeout: 5)); pausa(0.8); app.buttons["No"].tap(); pausa(1); XCTAssertTrue(avanza.label.contains("No"), avanza.label)
        app.swipeUp(); pausa(0.6); scatta("05-impostazioni-fondo")
        // Le domande sono fogli di Largo, non finestre di sistema: si aprono, dicono che cosa succede e con Annulla non cambia niente.
        app.buttons["Dimentica tutte le scelte"].tap(); XCTAssertTrue(app.buttons["domanda-annulla"].waitForExistence(timeout: 5), "dimentica senza chiedere"); pausa(0.8); scatta("05-domanda"); app.buttons["domanda-annulla"].tap(); pausa(0.8); XCTAssertFalse(app.buttons["domanda-annulla"].exists)
        tocca("chiudi-impostazioni"); pausa(1.2)
        let ordina = app.buttons["ordina"]; for _ in 0..<5 where !libera(ordina) { app.swipeUp(velocity: .slow); pausa(0.4) }
        XCTAssertEqual(ordina.label, "Per data"); ordina.tap(); XCTAssertTrue(app.buttons["Per spazio occupato"].waitForExistence(timeout: 5), "manca l'ordine per spazio"); pausa(0.8); scatta("02-ordina"); app.buttons["Per spazio occupato"].tap(); pausa(1.2); XCTAssertEqual(app.buttons["ordina"].label, "Per spazio"); scatta("02-per-spazio")
        ordina.tap(); XCTAssertTrue(app.buttons["Per numero di foto"].waitForExistence(timeout: 5)); pausa(0.8); app.buttons.matching(NSPredicate(format: "label == 'Per data'")).element(boundBy: app.buttons.matching(NSPredicate(format: "label == 'Per data'")).count - 1).tap(); pausa(1.2); XCTAssertEqual(app.buttons["ordina"].label, "Per data"); for _ in 0..<3 { app.swipeDown(velocity: .fast) }; pausa(0.8)
        let album = app.buttons["tutti-album"]; for _ in 0..<4 where !libera(album) { app.swipeUp(velocity: .slow); pausa(0.4) }
        album.tap(); pausa(1); scatta("06-album"); indietro()
    }

    /// Le schermate per il sito: un riepilogo pieno di foto diverse e quello che si vede dopo. Non è fra le prove complete.
    func testSito() {
        apri(); apriMese(1)
        for i in 0..<14 { app.buttons[i % 5 == 4 ? "tieni" : "elimina"].tap(); pausa(0.6) }
        scatta("70-sito-mazzo"); app.buttons["apri-cestino"].tap(); pausa(1.5); scatta("71-sito-rivedi")
        app.buttons["conferma-elimina"].tap(); conferma(); fotoHaFinito(); pausa(1.2); scatta("72-sito-fatto")
    }

    /// Non controlla niente: fa i gesti più comuni con calma, per guardare le animazioni nel video. Non è fra le prove complete.
    func testFilm() {
        apri(); pausa(3); apriMese(1); pausa(1)
        let c = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        // Metà strada e ritorno, poi le tre scelte.
        c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: -90, dy: 0)), withVelocity: 160, thenHoldForDuration: 0.6); pausa(1)
        for (x, y) in [(-230.0, 10.0), (230, 10), (0, -300)] { c.press(forDuration: 0.03, thenDragTo: c.withOffset(CGVector(dx: x, dy: y)), withVelocity: 500, thenHoldForDuration: 0); pausa(1.2) }
        app.buttons["annulla"].tap(); pausa(1.2); app.buttons["elimina"].tap(); pausa(1); app.buttons["tieni"].tap(); pausa(1)
        app.buttons["apri-cestino"].tap(); pausa(1.5); app.buttons.matching(identifier: "casella").firstMatch.tap(); pausa(1.2); app.buttons["riepilogo-chiudi"].firstMatch.tap(); pausa(1)
        app.buttons["chiudi"].tap(); pausa(2.5); scheda("Spazio"); pausa(2); scheda("Foto"); pausa(1)
    }

    func testMazzo() {
        apri(); apriMese(1); scatta("10-mazzo")
        XCTAssertTrue(contatore.contains("1 di"), contatore)
        XCTAssertFalse(app.buttons["chiudi"].frame.intersects(app.buttons["contatore"].frame), "Chiudi e la data si sovrappongono")
        trascina(-230, 20); XCTAssertTrue(contatore.contains("2 di"), "sinistra non elimina: \(contatore)")
        XCTAssertTrue(app.buttons["apri-cestino"].label.contains("1"), app.buttons["apri-cestino"].label)
        trascina(230, 20); XCTAssertTrue(contatore.contains("3 di"), "destra non tiene: \(contatore)")
        XCTAssertTrue(app.buttons["apri-cestino"].label.contains("1"))
        trascina(0, -330); XCTAssertTrue(contatore.contains("4 di"), "su non rimanda: \(contatore)")
        trascina(-40, 0); XCTAssertTrue(contatore.contains("4 di"), "un tocco piccolo non deve decidere: \(contatore)")
        app.buttons["annulla"].tap(); pausa(0.5); XCTAssertTrue(contatore.contains("3 di"), "annulla: \(contatore)")
        app.buttons["annulla"].tap(); app.buttons["annulla"].tap(); pausa(0.5); XCTAssertTrue(contatore.contains("1 di"), "annulla tre volte: \(contatore)")
        XCTAssertFalse(app.buttons["apri-cestino"].exists, "senza niente da eliminare il comando non serve")
        // Rapido: dieci scelte di fila con i pulsanti, senza aspettare le animazioni.
        app.buttons["elimina"].tap(); app.buttons["elimina"].tap(); app.buttons["tieni"].tap(); pausa(0.6); XCTAssertTrue(contatore.contains("4 di"), contatore)
        app.buttons["contatore"].tap(); pausa(2); scatta("11-informazioni"); app.buttons["informazioni-chiudi"].tap(); pausa(0.8); XCTAssertFalse(app.buttons["informazioni-chiudi"].exists, "le informazioni non si chiudono")
        app.buttons["apri-cestino"].tap(); pausa(1.2); scatta("12-riepilogo")
        // Un tocco toglie la spunta e la foto resta in vista; un altro la rimette.
        let c = app.buttons.matching(identifier: "casella"), n = c.count, prima = app.buttons["conferma-elimina"].label
        c.firstMatch.tap(); pausa(0.5); XCTAssertEqual(c.count, n, "la foto tenuta non deve sparire"); XCTAssertEqual(c.firstMatch.value as? String, "Non selezionata"); XCTAssertNotEqual(prima, app.buttons["conferma-elimina"].label); scatta("12-riepilogo-tenuta")
        c.firstMatch.tap(); pausa(0.5); XCTAssertEqual(c.firstMatch.value as? String, "Da eliminare"); XCTAssertEqual(prima, app.buttons["conferma-elimina"].label)
        // Cambiare idea su tutto è un tocco solo, e si torna indietro nello stesso punto.
        app.buttons["tieni-tutte"].tap(); pausa(0.5); scatta("12-riepilogo-niente"); XCTAssertEqual(app.buttons["conferma-elimina"].label, "Fine")
        app.buttons["rimetti-tutte"].tap(); pausa(0.5); XCTAssertEqual(prima, app.buttons["conferma-elimina"].label)
        app.buttons["riepilogo-chiudi"].firstMatch.tap(); pausa(0.8)
        app.buttons["chiudi"].tap(); pausa(1.2); scatta("13-casa-dopo")
        // Rientrando nello stesso mese si può ancora tornare su una foto già decisa.
        apriMese(1); let dove = contatore; XCTAssertTrue(dove.contains("4 di"), "non riprende da dove eri: \(dove)"); XCTAssertTrue(app.buttons["annulla"].isEnabled, "non si torna sulle foto già decise")
        app.buttons["annulla"].tap(); pausa(0.6); app.buttons["annulla"].tap(); pausa(0.6); XCTAssertTrue(contatore.contains("2 di"), contatore); scatta("13-torna-indietro")
        app.buttons["elimina"].tap(); app.buttons["tieni"].tap(); pausa(0.6); app.buttons["chiudi"].tap(); pausa(1.2)
        // Le scelte resistono alla chiusura dell'app.
        app.terminate(); apri(daCapo: false); pausa(1)
        XCTAssertTrue(app.buttons["cestino"].firstMatch.waitForExistence(timeout: 6), "le scelte si sono perse"); scatta("14-riaperta")
    }

    /// iOS chiude le app in sottofondo quando gli serve memoria. Riaprendo Largo il mazzo deve essere dov'era, con lo stesso conto; chiuso da te, non deve tornare.
    func testRipresa() {
        apri(); apriMese(1); let titolo = contatore
        elimina(); app.buttons["tieni"].tap(); pausa(1); XCTAssertTrue(contatore.contains("3 di"), contatore); let dove = contatore; XCTAssertNotEqual(titolo, dove)
        app.terminate(); pausa(1)
        app.launchArguments = ["-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]; app.launch()
        XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 30), "il mazzo non si riapre"); pausa(1.5); scatta("09-ripresa"); XCTAssertEqual(dove, contatore)
        XCTAssertTrue(app.buttons["annulla"].isEnabled); app.buttons["annulla"].tap(); pausa(0.6); XCTAssertTrue(contatore.contains("2 di"), "non si torna sulle foto di prima: \(contatore)")
        app.buttons["chiudi"].tap(); pausa(1.5); app.terminate(); pausa(1); apri(daCapo: false); pausa(2); XCTAssertFalse(app.buttons["contatore"].exists, "un mazzo chiuso non deve tornare")
        // A caso le foto cambiano ogni volta: qui devono essere proprio quelle di prima.
        tocca("caso"); XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 8)); pausa(1.2); app.buttons["tieni"].tap(); pausa(1); let caso = contatore
        app.terminate(); pausa(1); app.launch(); XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 30)); pausa(1.5); XCTAssertEqual(caso, contatore)
    }

    /// Il controllo di accessibilità di Apple: aree da toccare e nomi per VoiceOver devono essere a posto; il contrasto lo si legge nell'elenco, perché sopra le foto sbaglia.
    func testAccesso() throws {
        var trovati: [String] = []
        func esamina(_ dove: String) throws {
            try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .contrast]) { p in
                let tipo = p.auditType == .contrast ? "contrasto" : p.auditType == .hitRegion ? "area" : "nome", e = p.element
                let r = "ACCESSO \(dove), \(tipo): \(e?.label ?? "senza nome") [\(e?.identifier ?? "")] \(e.map { "\($0.frame.integral)" } ?? "") \(p.compactDescription)"
                trovati.append(tipo + "|" + r); print(r); return true
            }
        }
        apri(["-senzaAnalisi", "YES"]); try esamina("casa")
        tocca("impostazioni"); pausa(1); try esamina("impostazioni"); tocca("chiudi-impostazioni"); pausa(1.2)
        apriMese(1); app.buttons["elimina"].tap(); app.buttons["elimina"].tap(); pausa(1); try esamina("mazzo")
        app.buttons["apri-cestino"].tap(); pausa(1.2); try esamina("riepilogo"); app.buttons["riepilogo-chiudi"].firstMatch.tap(); pausa(0.8); app.buttons["chiudi"].tap(); pausa(1.2)
        scheda("Spazio"); try esamina("spazio")
        let a = XCTAttachment(string: trovati.joined(separator: "\n")); a.name = "accesso"; a.lifetime = .keepAlways; add(a)
        let gravi = trovati.filter { !$0.hasPrefix("contrasto|") }; XCTAssertTrue(gravi.isEmpty, gravi.joined(separator: " ; "))
    }

    /// A metà gesto si deve già capire che cosa succederà.
    func testMetaGesto() {
        apri(["-trascinaSinistra", "200"]); apriMese(1); scatta("22-verso-elimina"); app.terminate()
        apri(["-trascinaDestra", "95"]); apriMese(1); scatta("23-verso-tieni"); app.terminate()
        apri(); scheda("Spazio"); XCTAssertTrue(app.buttons["categoria-simili"].waitForExistence(timeout: 330)); pausa(3); scheda("Foto"); apriMese(0)
        var giri = 0; while !gruppo, giri < 40 { app.buttons["tieni"].tap(); giri += 1; pausa(0.15) }
        pausa(1); scatta("24-gruppo"); XCTAssertTrue(gruppo, "nessun gruppo nel mazzo")
        // Tutte insieme mai senza chiedere, e dicendo di no non cambia niente.
        let prima = contatore, quante = Int(numero(app.buttons["elimina"].label)) ?? 0; XCTAssertGreaterThan(quante, 0)
        eliminaTutte(); scatta("27-gruppo-chiede"); app.buttons["domanda-annulla"].tap(); pausa(0.8); XCTAssertEqual(prima, contatore); XCTAssertFalse(app.buttons["apri-cestino"].exists, "annullare non deve segnare niente")
        // Tutte: il riepilogo lo dice e con un tocco se ne salva una.
        eliminaTutte(); app.buttons["domanda-si"].tap(); pausa(1.2)
        app.buttons["apri-cestino"].tap(); pausa(1.2); scatta("28-riepilogo-avvisa"); let tutte = app.buttons["conferma-elimina"].label
        XCTAssertTrue(app.buttons["tieni-una"].exists, "il riepilogo non avvisa"); app.buttons["tieni-una"].tap(); pausa(0.8); XCTAssertFalse(app.buttons["tieni-una"].exists); scatta("29-riepilogo-una-resta"); XCTAssertNotEqual(tutte, app.buttons["conferma-elimina"].label)
        app.buttons["riepilogo-chiudi"].firstMatch.tap(); pausa(0.8); app.buttons["annulla"].tap(); pausa(0.8); XCTAssertTrue(gruppo, "annulla non riporta il gruppo")
        // Il comando rosso ne segna tante quante ne dice, e quella in vista resta.
        elimina(); pausa(0.8); scatta("25-dopo-gruppo"); XCTAssertEqual(app.buttons["apri-cestino"].label.filter(\.isNumber), "\(quante)")
    }

    func testFineMese() {
        apri(); apriMese(5); var giri = 0
        while !app.buttons["conferma-elimina"].exists, !app.buttons["fine-chiudi"].exists, giri < 40 { if giri % 3 == 0 { elimina() } else { app.buttons["tieni"].tap() }; giri += 1; pausa(0.15) }
        pausa(1); scatta("15-fine-mese")
        XCTAssertTrue(app.buttons["conferma-elimina"].exists)
        let prima = app.buttons["conferma-elimina"].label
        app.buttons["casella"].firstMatch.tap(); pausa(0.5); XCTAssertNotEqual(prima, app.buttons["conferma-elimina"].label, "salvare una foto non cambia il totale"); scatta("16-salvata")
        app.buttons["casella"].firstMatch.tap(); pausa(0.5); XCTAssertEqual(prima, app.buttons["conferma-elimina"].label)
        // Prima si rifiuta: non deve cambiare niente.
        app.buttons["conferma-elimina"].tap(); conferma(false); pausa(1); XCTAssertEqual(prima, app.buttons["conferma-elimina"].label)
        app.buttons["conferma-elimina"].tap(); conferma(); fotoHaFinito(); pausa(0.8); scatta("17-fatto")
        app.buttons["fatto-fine"].tap(); pausa(1.5); XCTAssertTrue(app.buttons["scheda-Foto"].isHittable); scatta("18-mese-finito")
        let finito = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mese-' AND label CONTAINS 'Finito'")).firstMatch
        for _ in 0..<8 where !libera(finito) { app.swipeUp(velocity: .slow); pausa(0.3) }
        finito.tap(); XCTAssertTrue(app.buttons["domanda-annulla"].waitForExistence(timeout: 5), "un mese finito riparte senza chiedere"); pausa(0.8); scatta("18-mese-domanda")
        app.buttons["Riguarda dall'inizio"].tap(); XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 8), "il mese non riparte")
    }

    func testGiorno() {
        apri(); tocca("giorno"); XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 6)); pausa(1); scatta("19-giorno"); var giri = 0
        while !app.buttons["fine-chiudi"].exists, giri < 20 { app.buttons["tieni"].tap(); giri += 1; pausa(0.2) }
        pausa(0.6); scatta("20-giorno-finito"); app.buttons["fine-chiudi"].tap(); pausa(1.2); scatta("21-casa-serie"); XCTAssertFalse(app.buttons["giorno"].exists, "le foto di oggi si ripropongono dopo averle viste")
    }

    /// Dal widget o dalla notifica, con l'app spenta, si arriva dritti alle foto di oggi.
    func testCollegamento() {
        apri(); app.terminate(); pausa(1)
        XCUIDevice.shared.system.open(URL(string: "largo://giorno")!)
        let chiede = sistema.buttons.matching(NSPredicate(format: "label IN {'Apri', 'Open'}")).firstMatch
        if chiede.waitForExistence(timeout: 4) { chiede.tap() }
        XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 20), "il collegamento non apre le foto di oggi"); pausa(0.8); scatta("26-collegamento"); let oggi = contatore
        // L'altro comando, con il mazzo ancora aperto: deve chiuderlo e chiedere quanto liberare.
        XCUIDevice.shared.system.open(URL(string: "largo://libera")!)
        if chiede.waitForExistence(timeout: 10) { chiede.tap() }
        // Con poco da liberare la domanda si salta e si comincia: il mazzo non è più quello di oggi.
        let c = app.buttons["contatore"], fine = Date().addingTimeInterval(20); while Date() < fine, !app.buttons["traguardo-tutto"].exists, !(c.exists && c.label != oggi) { pausa(0.5) }
        XCTAssertTrue(app.buttons["traguardo-tutto"].exists || (c.exists && c.label != oggi), "il comando non apre Libera spazio"); pausa(0.8); scatta("26-collegamento-libera")
    }

    /// Aspetta che l'analisi finisca, poi controlla che trovi quello che c'è davvero.
    func testSpazio() {
        apri(["-senzaAnalisi", "YES"]); scheda("Spazio"); scatta("30-spazio-inizio")
        XCTAssertTrue(app.buttons["categoria-simili"].waitForExistence(timeout: 330), "gli scatti simili non compaiono")
        for c in ["copie", "video", "difettose"] { _ = app.buttons["categoria-\(c)"].waitForExistence(timeout: 20) }
        pausa(4); scatta("31-spazio"); app.swipeUp(); pausa(0.8); scatta("32-spazio-2"); app.swipeUp(); pausa(0.8); scatta("33-spazio-3")
        // Un tocco mentre la lista scorre ancora la ferma e basta.
        app.swipeDown(); app.swipeDown(); app.swipeDown(); pausa(2.5)
        cerca("categoria-copie"); pausa(1.5); scatta("34-copie")
        // Una riga per foto, non le copie affiancate: togliendo la spunta restano tutte, rimettendola si torna come prima.
        let g = app.buttons.matching(identifier: "gruppo-copie"), quanti = g.count, totale = app.buttons["gruppi-elimina"].label; XCTAssertGreaterThan(quanti, 0, "mancano i doppioni")
        g.firstMatch.tap(); pausa(0.6); XCTAssertEqual(g.count, quanti, "la riga non deve sparire"); XCTAssertEqual(g.firstMatch.value as? String, "Restano tutte"); XCTAssertNotEqual(totale, app.buttons["gruppi-elimina"].label); scatta("34-copie-tenute")
        g.firstMatch.tap(); pausa(0.6); XCTAssertEqual(totale, app.buttons["gruppi-elimina"].label); indietro()
        cerca("categoria-simili"); pausa(1.5); scatta("35-simili")
        // La libreria di prova ha tre serie da 4, 5 e 6 scatti: se ne possono proporre 12, nemmeno uno di più.
        XCTAssertTrue(app.buttons["gruppi-elimina"].label.contains("12 foto"), "proposta sbagliata: " + app.buttons["gruppi-elimina"].label)
        // Il numero sul comando segue ogni tocco: se restasse fermo, eliminerebbe anche quelle tolte.
        let una = app.buttons.matching(NSPredicate(format: "label == 'Da eliminare'")).firstMatch.frame, punto = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: una.midX, dy: una.midY))
        punto.tap(); pausa(0.6); XCTAssertTrue(app.buttons["gruppi-elimina"].label.contains("11 foto"), "il comando non segue la scelta: " + app.buttons["gruppi-elimina"].label); scatta("35-simili-tolta")
        punto.tap(); pausa(0.6); XCTAssertTrue(app.buttons["gruppi-elimina"].label.contains("12 foto"), app.buttons["gruppi-elimina"].label)
        app.buttons["gruppi-elimina"].tap(); conferma(); fotoHaFinito(); app.buttons["fatto-fine"].tap(); pausa(1.5)
        if !app.buttons["categoria-video"].exists { indietro() }
        cerca("categoria-difettose"); pausa(1.2); scatta("37-difettose"); XCTAssertLessThanOrEqual(app.buttons.matching(identifier: "casella").count, 5, "foto buone fra quelle venute male")
        // Senza la barra di sistema il gesto dal bordo deve restare: qui si torna indietro così, altrove con il comando scritto.
        let bordo = app.coordinate(withNormalizedOffset: CGVector(dx: 0.004, dy: 0.5)); bordo.press(forDuration: 0.05, thenDragTo: bordo.withOffset(CGVector(dx: 320, dy: 0)), withVelocity: .default, thenHoldForDuration: 0); pausa(1.2)
        XCTAssertFalse(app.buttons["indietro"].exists, "il gesto dal bordo non torna indietro")
        for (n, f) in [("File e download", "38-file"), ("Contatti doppi", "39-contatti"), ("Le altre app", "40-guida")] { cerca("altro-\(n)"); pausa(1.5); scatta(f); indietro() }
    }

    /// Dal traguardo al riepilogo: il contatore cresce solo con quello che si elimina e si ferma quando basta.
    func testObiettivo() {
        apri(["-traguardoDiProva", "YES"]); scheda("Spazio"); XCTAssertTrue(app.buttons["categoria-simili"].waitForExistence(timeout: 330), "gli scatti simili non compaiono"); pausa(4)
        tocca("libera", 20); pausa(1.2); scatta("90-obiettivo"); app.buttons["obiettivo-chiudi"].tap(); pausa(0.8); XCTAssertFalse(app.buttons["obiettivo-chiudi"].exists, "il foglio non si chiude"); XCTAssertFalse(app.buttons["contatore"].exists, "chiudere non deve aprire il mazzo"); tocca("libera", 20); pausa(1.2)
        XCTAssertGreaterThan(app.buttons.matching(identifier: "traguardo").count, 0, "nessun traguardo proposto")
        app.buttons["traguardo"].firstMatch.tap(); XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 8), "il mazzo non si apre"); pausa(1.5); scatta("91-obiettivo-mazzo")
        XCTAssertTrue(contatore.contains("0 byte di"), contatore)
        app.buttons["tieni"].tap(); pausa(0.8); XCTAssertTrue(contatore.contains("0 byte di"), "tenere non libera: \(contatore)")
        elimina(); pausa(0.8); XCTAssertFalse(contatore.contains("0 byte di") && !app.buttons["conferma-elimina"].exists, "eliminare non conta: \(contatore)"); scatta("92-obiettivo-avanza")
        // Quello che si tiene dal cestino non conta più per il traguardo.
        if app.buttons["apri-cestino"].exists {
            app.buttons["apri-cestino"].tap(); pausa(1.2); app.buttons["tieni-tutte"].tap(); pausa(0.6)
            app.buttons["riepilogo-chiudi"].firstMatch.tap(); pausa(1); XCTAssertTrue(contatore.contains("0 byte di"), "tenere dal cestino conta ancora: \(contatore)")
            app.buttons["annulla"].tap(); pausa(0.6); elimina(); pausa(0.6)
        }
        var giri = 0; while !app.buttons["conferma-elimina"].exists, giri < 60 { elimina(); giri += 1; pausa(0.15) }
        pausa(1); scatta("93-obiettivo-raggiunto"); XCTAssertTrue(app.buttons["conferma-elimina"].exists); XCTAssertTrue(app.staticTexts["Traguardo raggiunto"].exists)
    }

    /// Gli screenshot vengono letti davvero: il testo è disegnato nelle immagini di prova.
    func testSchermate() {
        apri(); scheda("Spazio"); XCTAssertTrue(app.buttons["categoria-screenshot"].waitForExistence(timeout: 330))
        let letti = NSPredicate(format: "label CONTAINS 'scadut'"), fine = Date().addingTimeInterval(330)
        while Date() < fine, !letti.evaluate(with: app.buttons["categoria-screenshot"]) { pausa(1) }
        pausa(3); cerca("categoria-screenshot"); pausa(1.5); scatta("36-screenshot")
        for t in ["Non servono più", "Biglietti e prenotazioni"] { XCTAssertTrue(app.staticTexts[t].exists, "manca \(t)") }
        // Una passata di lato sceglie le tre foto della prima riga, un'altra le lascia.
        let c = app.buttons.matching(identifier: "casella"), da = c.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)), a = c.element(boundBy: 2).coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        da.press(forDuration: 0.02, thenDragTo: a, withVelocity: .slow, thenHoldForDuration: 0.1); pausa(0.5); scatta("36-screenshot-passata"); XCTAssertTrue(app.buttons["griglia-elimina"].label.contains("3 foto"), "la passata non sceglie: " + app.buttons["griglia-elimina"].label)
        da.press(forDuration: 0.02, thenDragTo: a, withVelocity: .slow, thenHoldForDuration: 0.1); pausa(0.5); XCTAssertFalse(app.buttons["griglia-elimina"].exists, "la seconda passata non toglie")
        app.buttons["seleziona-Non servono più"].tap(); pausa(0.6); scatta("36-screenshot-scelti")
        // Codice, treno, pacco e sconto: il concerto deve ancora venire.
        XCTAssertTrue(app.buttons["griglia-elimina"].label.contains("4 foto"), app.buttons["griglia-elimina"].label)
    }

    /// Unire elimina delle schede: si controlla che tocchi solo quelle giuste e che non perda recapiti.
    func testContatti() {
        apri(); scheda("Spazio"); cerca("altro-Contatti doppi"); XCTAssertTrue(app.staticTexts["Stesso numero o email"].waitForExistence(timeout: 15), "Marta non risulta doppia"); pausa(0.5); scatta("45-contatti")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Marta Prova'")).count, 2)
        XCTAssertTrue(app.staticTexts["Solo lo stesso nome"].exists, "i due Luca vanno segnalati a parte")
        XCTAssertFalse(app.staticTexts["Anna Esempio"].exists); XCTAssertFalse(app.staticTexts["Paolo Campione"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Aggiunge' AND label CONTAINS '@example.com'")).firstMatch.exists, "l'email in più si perderebbe")
        app.buttons["Unisci"].firstMatch.tap(); pausa(1); scatta("46-contatti-conferma")
        app.buttons["domanda-si"].tap(); XCTAssertTrue(app.buttons["domanda-capito"].waitForExistence(timeout: 20), "l'unione non arriva in fondo"); pausa(0.6); XCTAssertTrue(avviso.contains("Contatto unito"), avviso); scatta("47-contatti-esito"); capito(); pausa(0.8); scatta("47-contatti-uniti")
        XCTAssertFalse(app.staticTexts["Stesso numero o email"].exists); XCTAssertTrue(app.staticTexts["Solo lo stesso nome"].exists, "i due Luca non andavano toccati")
    }

    /// Fra i doppi deve comparire solo il file davvero identico; quello diverso di un byte no.
    func testFile() {
        apri(["-cartellaDiProva", "YES"]); scheda("Spazio"); cerca("altro-File e download"); XCTAssertTrue(app.staticTexts["Doppi"].waitForExistence(timeout: 15)); pausa(0.5); scatta("48-file")
        XCTAssertTrue(app.buttons["scegli-Bolletta copia.pdf"].exists); XCTAssertTrue(app.buttons["scegli-Bolletta.pdf"].exists); XCTAssertFalse(app.buttons["scegli-Quasi uguale.pdf"].exists, "un file diverso passa per doppio")
        app.buttons["scegli-Bolletta copia.pdf"].tap(); pausa(0.5); let uno = app.buttons["file-elimina"].label; app.buttons["scegli-Bolletta.pdf"].tap(); pausa(0.5); XCTAssertTrue(app.buttons["file-elimina"].label.contains("Elimina 2"), "il comando non segue la scelta: " + app.buttons["file-elimina"].label)
        app.buttons["scegli-Bolletta.pdf"].tap(); pausa(0.5); XCTAssertEqual(uno, app.buttons["file-elimina"].label); app.buttons["file-elimina"].tap(); pausa(1); scatta("49-file-conferma")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Bolletta copia.pdf'")).count > 0, "la conferma non dice quale file")
        app.buttons["domanda-si"].tap(); XCTAssertTrue(app.buttons["domanda-capito"].waitForExistence(timeout: 10)); pausa(0.6); XCTAssertTrue(avviso.contains("Eliminato 1 file"), avviso)
        capito(); pausa(1.5); XCTAssertFalse(app.staticTexts["Doppi"].exists, "la copia c'è ancora")
        // Un file già su iCloud: si può togliere solo dall'iPhone. Il comando compare solo se vale per tutti quelli scelti.
        app.buttons["scegli-Regata finta.mov"].tap(); pausa(0.5); scatta("49-file-icloud"); XCTAssertTrue(app.buttons["file-elimina"].exists)
        app.buttons["file-icloud"].tap(); XCTAssertTrue(app.buttons["domanda-capito"].waitForExistence(timeout: 10)); pausa(0.6); XCTAssertTrue(avviso.contains("solo su iCloud"), avviso); capito(); pausa(1)
        XCTAssertFalse(app.buttons["scegli-Regata finta.mov"].exists)
        // Dove iOS non offre un cestino il file resta al suo posto, e Largo lo dice.
        let c = app.buttons["scegli-Contratto vecchio.pdf"]; c.tap(); pausa(0.4); app.buttons["file-elimina"].tap(); pausa(1); app.buttons["domanda-si"].tap()
        XCTAssertTrue(app.buttons["domanda-capito"].waitForExistence(timeout: 10)); pausa(0.6); scatta("49-file-rimasto"); XCTAssertTrue(avviso.contains("non offre un cestino"), avviso); XCTAssertFalse(avviso.contains("Eliminat"))
        capito(); XCTAssertTrue(c.waitForExistence(timeout: 10), "il file rifiutato dal cestino è sparito")
    }

    // MARK: Gmail e Drive, con servizi finti: nessuna prova tocca posta o file veri

    private var conto: String { app.staticTexts["contatore"].label }
    private func apriServizio(_ n: String) { apri(["-serviziFinti", "YES"]); scheda("Spazio"); cerca("altro-\(n)"); XCTAssertTrue(app.buttons["servizio-scorri"].waitForExistence(timeout: 60), "la lettura non arriva in fondo") }

    /// Dalla lista allo scorrimento al riepilogo: quello che è protetto non compare, e tutto si può rimettere a posto.
    func testPosta() {
        apriServizio("Gmail"); scatta("50-posta-legge")
        let ferma = app.staticTexts["Allegati pesanti"]; for _ in 0..<30 where !ferma.exists { app.swipeUp(velocity: .slow); pausa(0.4) }
        XCTAssertTrue(ferma.exists, "mancano gli allegati"); scatta("51-posta-lista"); app.swipeUp(); pausa(0.6); scatta("52-posta-avvisi")
        for n in ["Anna Esempio", "Banca di Prova", "Notaio di Prova"] { XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", n)).count, 0, "ha proposto \(n)") }
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }; pausa(8)
        let riga = app.buttons["scegli-Bottega Lampo"]; XCTAssertTrue(riga.waitForExistence(timeout: 10)); riga.tap(); pausa(0.6); scatta("53-posta-scelta"); app.buttons["servizio-altro"].tap(); XCTAssertTrue(app.buttons["opzioni-chiudi"].waitForExistence(timeout: 5), "Altro non si apre"); pausa(0.8); scatta("53-posta-altro"); app.buttons["opzioni-chiudi"].tap(); pausa(0.8)
        XCTAssertTrue(app.buttons["servizio-rivedi"].exists, "la scelta non si vede"); riga.tap(); pausa(0.5); XCTAssertFalse(app.buttons["servizio-rivedi"].exists, "la scelta non si toglie")
        app.buttons["servizio-scorri"].tap(); pausa(1.2); scatta("54-posta-mazzo"); XCTAssertTrue(conto.hasPrefix("1 di"), conto)
        // Il foglio si chiude con il suo comando e anche tirandolo giù.
        let guarda = app.buttons["Guarda che cosa c'è dentro"], chiudi = app.buttons["mucchio-chiudi"]
        guarda.tap(); XCTAssertTrue(chiudi.waitForExistence(timeout: 5), "non si vede che cosa c'è dentro"); pausa(0.8); scatta("54-posta-dentro"); chiudi.tap(); pausa(0.8); XCTAssertFalse(chiudi.exists, "il foglio non si chiude")
        guarda.tap(); XCTAssertTrue(chiudi.waitForExistence(timeout: 5)); pausa(0.8); let presa = chiudi.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: 90, dy: 0)); presa.press(forDuration: 0.05, thenDragTo: presa.withOffset(CGVector(dx: 0, dy: 260))); pausa(1); XCTAssertFalse(chiudi.exists, "tirato giù, il foglio non si chiude")
        XCTAssertFalse(app.buttons["chiudi"].frame.intersects(app.staticTexts["contatore"].frame), "Chiudi e il conto si sovrappongono")
        trascina(-230, 20); XCTAssertTrue(conto.hasPrefix("2 di"), "sinistra: \(conto)"); trascina(230, 20); XCTAssertTrue(conto.hasPrefix("3 di"), "destra: \(conto)"); trascina(0, -330); XCTAssertTrue(conto.hasPrefix("4 di"), "su: \(conto)")
        XCTAssertTrue(app.buttons["apri-cestino"].label.contains("1"), app.buttons["apri-cestino"].label)
        app.buttons["annulla"].tap(); pausa(0.5); app.buttons["annulla"].tap(); pausa(0.5); XCTAssertTrue(conto.hasPrefix("2 di"), "annulla: \(conto)"); app.buttons["elimina"].tap(); pausa(0.6); scatta("55-posta-mazzo-dopo")
        let alto = numero(app.buttons["apri-cestino"].label.replacingOccurrences(of: "Rivedi, ", with: "")); app.buttons["apri-cestino"].tap(); pausa(1.2); scatta("56-posta-riepilogo"); XCTAssertEqual(alto, numero(app.buttons["servizio-cestina"].label), "il conto in alto e quello sul comando sono diversi")
        // Sotto al riepilogo c'è ancora la lista intera: si contano solo le righe che si possono toccare.
        let righe = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scegli-'")); func t() -> [XCUIElement] { righe.allElementsBoundByIndex.filter(\.isHittable) }
        let prima = app.buttons["servizio-cestina"].label; XCTAssertEqual(t().count, 2); let seconda = t().last!; seconda.tap(); pausa(0.6); XCTAssertEqual(t().count, 2, "la riga non deve sparire"); XCTAssertNotEqual(prima, app.buttons["servizio-cestina"].label)
        seconda.tap(); pausa(0.6); XCTAssertEqual(prima, app.buttons["servizio-cestina"].label)
        app.buttons["tieni-tutte"].tap(); pausa(0.6); scatta("56-posta-niente"); XCTAssertEqual(app.buttons["servizio-cestina"].label, "Fine"); app.buttons["rimetti-tutte"].tap(); pausa(0.6); XCTAssertEqual(prima, app.buttons["servizio-cestina"].label)
        app.buttons["servizio-cestina"].tap(); pausa(1); scatta("57-posta-conferma"); app.buttons["domanda-si"].tap()
        XCTAssertTrue(app.staticTexts["fatto"].waitForExistence(timeout: 20), "manca la schermata finale, " + messaggio); pausa(1); scatta("58-posta-fatto")
        app.buttons["servizio-rimetti"].tap(); pausa(1.5); app.buttons["chiudi"].firstMatch.tap(); pausa(1); XCTAssertTrue(app.buttons["servizio-scorri"].waitForExistence(timeout: 60)); pausa(8); for _ in 0..<3 { app.swipeDown(velocity: .fast) }; pausa(0.8)
        XCTAssertTrue(app.buttons["scegli-Bottega Lampo"].waitForExistence(timeout: 20), "rimettere a posto non riporta la posta")
    }

    func testDrive() {
        apriServizio("Google Drive"); pausa(1.5); scatta("60-drive"); for n in ["Tesi definitiva.pdf", "Video del collega.mp4", "Contratto.pdf", "Bloccato.zip"] { XCTAssertFalse(app.buttons["scegli-\(n)"].exists, "ha proposto \(n)") }
        app.buttons["scegli-Dispense.pdf"].tap(); pausa(0.5); app.buttons["servizio-rivedi"].tap(); pausa(1); scatta("61-drive-riepilogo"); XCTAssertTrue(app.buttons["servizio-cestina"].label.contains("2 file"), app.buttons["servizio-cestina"].label)
        app.buttons["servizio-cestina"].tap(); pausa(0.8); app.buttons["domanda-si"].tap(); XCTAssertTrue(app.staticTexts["fatto"].waitForExistence(timeout: 20)); pausa(1); scatta("62-drive-fatto"); app.buttons["fatto-fine"].tap(); pausa(1)
        XCTAssertFalse(app.buttons["scegli-Dispense.pdf"].exists, "le copie sono ancora in elenco")
        // Fino in fondo con i comandi: dopo l'ultimo file entra il riepilogo.
        app.buttons["servizio-scorri"].tap(); pausa(1); scatta("63-drive-mazzo"); var giri = 0; while app.buttons["tieni"].exists, giri < 20 { (giri == 1 ? app.buttons["elimina"] : app.buttons["tieni"]).tap(); giri += 1; pausa(0.35) }
        pausa(1); scatta("64-drive-fine"); XCTAssertTrue(app.buttons["servizio-cestina"].exists)
    }

    /// Senza un codice la schermata dice come averlo, e non accetta un testo qualunque.
    func testCollega() {
        apri(); scheda("Spazio"); cerca("altro-Gmail"); pausa(1); scatta("65-collega"); let campo = app.descendants(matching: .any)["servizio-id"].firstMatch
        for _ in 0..<4 where !campo.isHittable { app.swipeUp(velocity: .slow); pausa(0.4) }
        campo.tap(); campo.typeText("ciao"); app.buttons["servizio-codice"].tap(); pausa(0.8); scatta("66-collega-errore"); XCTAssertTrue(app.staticTexts["servizio-guaio"].exists, "accetta un codice sbagliato")
        for _ in 0..<4 where !campo.isHittable { app.swipeUp(velocity: .slow); pausa(0.4) }
        campo.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap(); campo.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "1234567890-abcdef.apps.googleusercontent.com"); app.buttons["servizio-codice"].tap(); pausa(0.8)
        XCTAssertTrue(app.buttons["servizio-collega"].waitForExistence(timeout: 5), "il codice giusto non basta"); scatta("67-collega-pronto")
    }

    private func indietro() { app.buttons["indietro"].firstMatch.tap(); pausa(0.9) }
    private func cerca(_ id: String) {
        let b = app.buttons[id].firstMatch
        // Durante l'analisi compaiono righe nuove e quelle sotto si spostano: si tocca solo quando la riga è ferma.
        for k in 0..<20 {
            if libera(b) { let y = b.frame.minY; pausa(0.6); if libera(b), b.frame.minY == y {
                    b.tap()
                    // Se proprio in quell'istante la lista si è mossa il tocco va a vuoto: si riprova.
                    if !(id.hasPrefix("altro-") || id.hasPrefix("categoria-")) || app.buttons["indietro"].waitForExistence(timeout: 8) { return }
                }; continue }
            k % 10 < 5 ? app.swipeUp(velocity: .slow) : app.swipeDown(velocity: .slow); pausa(0.3)
        }
        XCTFail("manca \(id)")
    }

    func testVideo() {
        executionTimeAllowance = 840
        apri(); scheda("Spazio"); XCTAssertTrue(app.buttons["categoria-video"].waitForExistence(timeout: 330)); cerca("categoria-video"); pausa(1.2)
        app.buttons["scorri-categoria"].tap(); pausa(3); scatta("41-video-mazzo")
        // Il cursore scorre il video, non la carta: il gesto è lo stesso, ma la foto deve restare dov'è.
        let k = app.descendants(matching: .any)["cursore"].firstMatch; app.buttons["Pausa"].tap(); pausa(0.5)
        k.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).press(forDuration: 0.05, thenDragTo: k.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.2); pausa(1); scatta("41-video-cursore")
        let dove = Int((k.value as? String)?.split(separator: ":").last ?? "") ?? 0
        XCTAssertTrue((7...11).contains(dove), "il cursore non sposta il video: \(k.value ?? "")"); XCTAssertTrue(app.buttons["Riprendi"].exists, "la carta si è mossa insieme al cursore")
        app.buttons["chiudi"].tap(); pausa(1)
        app.buttons["casella"].firstMatch.tap(); pausa(0.4); scatta("42-video-griglia"); app.buttons["comprimi"].tap()
        // Cambiare idea a metà: l'anteprima di prima si annulla mentre sta ancora leggendo il video, e l'app cadeva.
        let q = app.buttons; XCTAssertTrue(q["720p"].waitForExistence(timeout: 10)); pausa(4); q["720p"].tap(); pausa(3); q["1080p"].tap()
        // Si guarda ogni tre secondi: ogni controllo fa lavorare anche Largo, e qui il codificatore è solo software.
        let anteprima = app.descendants(matching: .any)["confronto"].firstMatch, da = Date(); while !anteprima.exists, Date().timeIntervalSince(da) < 240 { pausa(3) }
        print("Tempo: anteprima dopo \(Int(Date().timeIntervalSince(da))) s"); XCTAssertTrue(anteprima.exists, "manca l'anteprima della compressione"); pausa(0.5); scatta("43-comprimi")
        app.buttons["avvia-comprimi"].tap(); pausa(4); if app.buttons["Interrompi"].exists { app.buttons["Interrompi"].tap(); XCTAssertTrue(app.buttons["avvia-comprimi"].waitForExistence(timeout: 60), "non si interrompe"); pausa(1); app.buttons["avvia-comprimi"].tap() }
        compressioneFinita(); conferma(); pausa(2.5); scatta("44-compresso")
    }

    /// Apre uno strumento e tocca il video di dodici secondi. I video devono stare dal più pesante al più leggero.
    @discardableResult private func strumento(_ s: String) -> XCUIElement {
        cerca("strumento-\(s)")
        XCTAssertTrue(app.buttons["casella"].firstMatch.waitForExistence(timeout: 90), "non c'è nessun video da scegliere"); pausa(0.8); scatta("69-quale-video-\(s)")
        let pesi = app.buttons.matching(identifier: "casella").allElementsBoundByIndex.compactMap { v in v.label.range(of: "[0-9,]+ MB", options: .regularExpression).flatMap { Double(v.label[$0].dropLast(3).replacingOccurrences(of: ",", with: ".")) } }
        XCTAssertEqual(pesi.count, 3); XCTAssertEqual(pesi, pesi.sorted(by: >), "i video non sono in ordine di peso")
        let v = app.buttons.matching(NSPredicate(format: "identifier == 'casella' AND label CONTAINS '0:12'")).firstMatch; v.tap(); pausa(1.5)
        return v
    }

    /// Viene dopo testVideo, che ha bisogno del video ancora intero: l'ordine è quello alfabetico.
    /// Accorciare deve sostituire il video, dopo la conferma di iOS, e dire quanto si recupera.
    func testVideoTaglia() {
        apri(); scheda("Spazio"); let v = strumento("comprimi"), avanti = app.buttons["video-continua"]; scatta("69-video-scelto")
        XCTAssertTrue(avanti.isEnabled, "il video scelto non si vede in fondo: \(avanti.label)"); v.tap(); pausa(0.5); XCTAssertFalse(avanti.isEnabled, "senza video si va avanti lo stesso")
        v.tap(); pausa(0.5); avanti.tap(); XCTAssertTrue(app.buttons["avvia-comprimi"].waitForExistence(timeout: 20)); app.buttons["comprimi-chiudi"].tap(); pausa(1); indietro()
        strumento("taglia"); let b = app.buttons["taglia-salva"]; XCTAssertTrue(b.waitForExistence(timeout: 15)); pausa(4); scatta("74-taglia"); XCTAssertFalse(b.isEnabled, "senza accorciare non c'è niente da fare")
        XCTAssertGreaterThan(app.buttons["taglia-chiudi"].frame.minY, 50, "la testata finisce sotto l'orologio")
        let m = app.descendants(matching: .any)["taglia-fine"].firstMatch, c = m.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        c.press(forDuration: 0.1, thenDragTo: c.withOffset(CGVector(dx: -150, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.2); pausa(1); scatta("75-taglia-accorciato")
        XCTAssertTrue(b.isEnabled, "la maniglia non accorcia"); XCTAssertTrue(b.label.contains("recupera"), b.label)
        b.tap(); XCTAssertTrue(sistema.alerts.firstMatch.waitForExistence(timeout: 90), "il taglio non arriva in fondo, " + messaggio); conferma()
        XCTAssertTrue(app.buttons["domanda-capito"].waitForExistence(timeout: 30), "manca la conferma finale"); pausa(0.6); XCTAssertTrue(avviso.contains("Video accorciato"), avviso); scatta("76-taglia-fatto"); capito(); pausa(1)
    }

    /// Luminosità media di una riga di sfondo in alto a sinistra, da 0 a 1.
    private func chiarore() -> Double {
        guard let c = XCUIScreen.main.screenshot().image.cgImage?.cropping(to: CGRect(x: 4, y: 330, width: 24, height: 24)) else { return 1 }
        var p = [UInt8](repeating: 0, count: 1)
        CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)?.draw(c, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Double(p[0]) / 255
    }

    func testScuroEGrande() {
        // Il tema si imposta nell'app: quello del simulatore non cambia sempre in tempo, e le schermate risultavano chiare.
        let grande = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        apri(grande); pausa(2); scatta("80-casa-grande"); apriMese(1); scatta("84-mazzo-grande"); app.buttons["elimina"].tap(); pausa(0.8); app.buttons["apri-cestino"].tap(); pausa(1.2); scatta("85-riepilogo-grande")
        app.buttons["riepilogo-chiudi"].firstMatch.tap(); pausa(0.8); app.buttons["chiudi"].tap(); pausa(1.2); scheda("Spazio"); scatta("81-spazio-grande"); app.terminate()
        apri(["-tema", "scuro"]); pausa(1.5); scatta("82-casa-scura"); scheda("Spazio"); pausa(1); scatta("83-spazio-scuro")
        XCTAssertLessThan(chiarore(), 0.5, "il tema scuro non è attivo")
        scheda("Foto"); apriMese(1); scatta("86-mazzo-scuro"); app.buttons["elimina"].tap(); pausa(0.8); app.buttons["apri-cestino"].tap(); pausa(1.2); scatta("87-riepilogo-scuro")
    }
}
