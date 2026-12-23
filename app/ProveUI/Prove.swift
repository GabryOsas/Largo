import XCTest

/// Prove con le dita: ogni prova apre l'app vera su una libreria vera e controlla quello che si vede.
@MainActor final class Prove: XCTestCase {
    private let app = XCUIApplication()
    private let sistema = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws { continueAfterFailure = false }

    private func apri(_ argomenti: [String] = [], daCapo: Bool = true) {
        app.launchArguments = ["-AppleLanguages", "(it)", "-AppleLocale", "it_IT"] + (daCapo ? ["-daCapo", "YES"] : []) + argomenti
        app.launch()
        XCTAssertTrue(app.buttons["giorno"].waitForExistence(timeout: 30), "la casa non compare")
    }

    private func scatta(_ nome: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = nome; a.lifetime = .keepAlways; add(a)
    }
    private func pausa(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    private func tocca(_ id: String, _ attesa: Double = 8) {
        let b = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: attesa), "manca \(id)"); b.tap()
    }
    private func scheda(_ n: String) { app.tabBars.buttons[n].firstMatch.tap(); pausa(1.2) }
    private var contatore: String { app.buttons["contatore"].label }

    /// Trascina la carta come un dito: parte dal centro e finisce oltre la soglia.
    private func trascina(_ dx: CGFloat, _ dy: CGFloat) {
        let c = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        c.press(forDuration: 0.03, thenDragTo: c.withOffset(CGVector(dx: dx, dy: dy)), withVelocity: .fast, thenHoldForDuration: 0)
        pausa(0.5)
    }

    /// Trova un mese, anche se è più in basso, e lo apre.
    private func apriMese(_ quale: Int = 0) {
        let mesi = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mese-'"))
        for _ in 0..<8 where mesi.count <= quale || !mesi.element(boundBy: quale).isHittable { app.swipeUp(velocity: .slow); pausa(0.3) }
        mesi.element(boundBy: quale).tap()
        XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 8), "il mazzo non si apre"); pausa(1.2)
    }

    /// Risponde al messaggio di iOS.
    private func conferma(_ si: Bool = true) {
        let a = sistema.alerts.firstMatch
        XCTAssertTrue(a.waitForExistence(timeout: 12), "iOS non chiede conferma"); scatta("sistema-conferma")
        let b = a.buttons.allElementsBoundByIndex
        let elimina = b.first { let t = $0.label.lowercased(); return (t.contains("elimina") || t.contains("delete")) && !t.contains("non") && !t.contains("don") } ?? b.last!
        (si ? elimina : b.first { $0.label != elimina.label } ?? b[0]).tap()
    }

    func testCasa() {
        apri(); pausa(3); scatta("01-casa")
        app.swipeUp(); pausa(1); scatta("02-casa-mesi")
        app.swipeDown(); app.swipeDown(); pausa(0.5)
        app.segmentedControls.buttons["Album"].tap(); pausa(1); scatta("03-album")
        app.segmentedControls.buttons["Mesi"].tap()
        tocca("impostazioni"); pausa(1); scatta("04-impostazioni"); app.swipeUp(); pausa(0.6); scatta("05-impostazioni-fondo")
    }

    func testMazzo() {
        apri(); apriMese(1); scatta("10-mazzo")
        XCTAssertTrue(contatore.contains("1 di"), contatore)
        trascina(-230, 20); XCTAssertTrue(contatore.contains("2 di"), "sinistra non elimina: \(contatore)")
        XCTAssertTrue(app.buttons["apri-cestino"].label.contains("1"), app.buttons["apri-cestino"].label)
        trascina(230, 20); XCTAssertTrue(contatore.contains("3 di"), "destra non tiene: \(contatore)")
        XCTAssertTrue(app.buttons["apri-cestino"].label.contains("1"))
        trascina(0, -330); XCTAssertTrue(contatore.contains("4 di"), "su non rimanda: \(contatore)")
        trascina(-40, 0); XCTAssertTrue(contatore.contains("4 di"), "un tocco piccolo non deve decidere: \(contatore)")
        app.buttons["annulla"].tap(); pausa(0.5); XCTAssertTrue(contatore.contains("3 di"), "annulla: \(contatore)")
        app.buttons["annulla"].tap(); app.buttons["annulla"].tap(); pausa(0.5); XCTAssertTrue(contatore.contains("1 di"), "annulla tre volte: \(contatore)")
        XCTAssertFalse(app.buttons["apri-cestino"].isEnabled, "il cestino doveva tornare vuoto")
        // Rapido: dieci scelte di fila con i pulsanti, senza aspettare le animazioni.
        app.buttons["elimina"].tap(); app.buttons["elimina"].tap(); app.buttons["tieni"].tap(); pausa(0.6); XCTAssertTrue(contatore.contains("4 di"), contatore)
        app.buttons["contatore"].tap(); pausa(2); scatta("11-informazioni"); app.swipeDown(velocity: .fast); pausa(0.8)
        app.buttons["apri-cestino"].tap(); pausa(1.2); scatta("12-riepilogo")
        app.buttons["riepilogo-chiudi"].firstMatch.tap(); pausa(0.8)
        app.buttons["chiudi"].tap(); pausa(1.2); scatta("13-casa-dopo")
        // Le scelte resistono alla chiusura dell'app.
        app.terminate(); apri(daCapo: false); pausa(1)
        XCTAssertTrue(app.buttons["cestino"].firstMatch.waitForExistence(timeout: 6), "le scelte si sono perse"); scatta("14-riaperta")
    }

    /// A metà gesto si deve già capire che cosa succederà.
    func testMetaGesto() {
        apri(["-trascina", "-120"]); apriMese(1); scatta("22-verso-elimina"); app.terminate()
        apri(["-trascina", "95"]); apriMese(1); scatta("23-verso-tieni"); app.terminate()
        apri(); scheda("Spazio"); XCTAssertTrue(app.buttons["categoria-simili"].waitForExistence(timeout: 150)); pausa(3); scheda("Foto"); apriMese(0)
        var giri = 0; while !app.buttons["tieni-solo"].exists, giri < 40 { app.buttons["tieni"].tap(); giri += 1; pausa(0.15) }
        pausa(1); scatta("24-gruppo"); XCTAssertTrue(app.buttons["tieni-solo"].exists, "nessun gruppo nel mazzo"); app.buttons["tieni-solo"].tap(); pausa(0.6); scatta("25-dopo-gruppo")
    }

    func testFineMese() {
        apri(); apriMese(5); var giri = 0
        while !app.buttons["conferma-elimina"].exists, !app.buttons["fine-chiudi"].exists, giri < 40 { app.buttons[giri % 3 == 0 ? "elimina" : "tieni"].tap(); giri += 1; pausa(0.15) }
        pausa(1); scatta("15-fine-mese")
        XCTAssertTrue(app.buttons["conferma-elimina"].exists)
        let prima = app.buttons["conferma-elimina"].label
        app.buttons["casella"].firstMatch.tap(); pausa(0.5); XCTAssertNotEqual(prima, app.buttons["conferma-elimina"].label, "salvare una foto non cambia il totale"); scatta("16-salvata")
        app.buttons["casella"].firstMatch.tap(); pausa(0.5); XCTAssertEqual(prima, app.buttons["conferma-elimina"].label)
        // Prima si rifiuta: non deve cambiare niente.
        app.buttons["conferma-elimina"].tap(); conferma(false); pausa(1); XCTAssertEqual(prima, app.buttons["conferma-elimina"].label)
        app.buttons["conferma-elimina"].tap(); conferma(); XCTAssertTrue(app.staticTexts["fatto"].waitForExistence(timeout: 12), "manca la schermata finale"); pausa(0.8); scatta("17-fatto")
        app.buttons["fatto-fine"].tap(); pausa(1.5); XCTAssertTrue(app.buttons["giorno"].exists); scatta("18-mese-finito")
    }

    func testGiorno() {
        apri(); tocca("giorno"); XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 6)); pausa(1); scatta("19-giorno"); var giri = 0
        while !app.buttons["fine-chiudi"].exists, giri < 20 { app.buttons["tieni"].tap(); giri += 1; pausa(0.2) }
        pausa(0.6); scatta("20-giorno-finito"); app.buttons["fine-chiudi"].tap(); pausa(1.2); scatta("21-casa-serie")
    }

    /// Dal widget o dalla notifica, con l'app spenta, si arriva dritti alle foto di oggi.
    func testCollegamento() {
        apri(); app.terminate(); pausa(1)
        XCUIDevice.shared.system.open(URL(string: "largo://giorno")!)
        let chiede = sistema.buttons.matching(NSPredicate(format: "label IN {'Apri', 'Open'}")).firstMatch
        if chiede.waitForExistence(timeout: 4) { chiede.tap() }
        XCTAssertTrue(app.buttons["contatore"].waitForExistence(timeout: 20), "il collegamento non apre le foto di oggi"); pausa(0.8); scatta("26-collegamento")
    }

    /// Aspetta che l'analisi finisca, poi controlla che trovi quello che c'è davvero.
    func testSpazio() {
        apri(["-senzaAnalisi", "YES"]); scheda("Spazio"); scatta("30-spazio-inizio")
        XCTAssertTrue(app.buttons["categoria-simili"].waitForExistence(timeout: 150), "gli scatti simili non compaiono")
        for c in ["copie", "video", "screenshot", "difettose"] { _ = app.buttons["categoria-\(c)"].waitForExistence(timeout: 20) }
        pausa(4); scatta("31-spazio"); app.swipeUp(); pausa(0.8); scatta("32-spazio-2"); app.swipeUp(); pausa(0.8); scatta("33-spazio-3")
        app.swipeDown(); app.swipeDown(); app.swipeDown(); pausa(0.6)
        cerca("categoria-copie"); pausa(1.5); scatta("34-copie"); indietro()
        cerca("categoria-simili"); pausa(1.5); scatta("35-simili")
        // La libreria di prova ha tre serie da 4, 5 e 6 scatti: se ne possono proporre 12, nemmeno uno di più.
        XCTAssertTrue(app.buttons["gruppi-elimina"].label.contains("12 foto"), "proposta sbagliata: " + app.buttons["gruppi-elimina"].label)
        app.buttons["gruppi-elimina"].tap(); conferma(); XCTAssertTrue(app.staticTexts["fatto"].waitForExistence(timeout: 12)); app.buttons["fatto-fine"].tap(); pausa(1.5)
        if !app.buttons["categoria-video"].exists { indietro() }
        cerca("categoria-screenshot"); pausa(1.2); app.buttons["casella"].firstMatch.tap(); pausa(0.4); scatta("36-screenshot"); indietro()
        cerca("categoria-difettose"); pausa(1.2); scatta("37-difettose"); XCTAssertLessThanOrEqual(app.buttons.matching(identifier: "casella").count, 5, "foto buone fra quelle venute male"); indietro()
        for (n, f) in [("File e download", "38-file"), ("Contatti doppi", "39-contatti"), ("Le altre app", "40-guida")] { cerca("altro-\(n)"); pausa(1.5); scatta(f); indietro() }
    }

    /// Unire elimina delle schede: si controlla che tocchi solo quelle giuste e che non perda recapiti.
    func testContatti() {
        apri(); scheda("Spazio"); cerca("altro-Contatti doppi"); XCTAssertTrue(app.staticTexts["Stesso numero o email"].waitForExistence(timeout: 15), "Marta non risulta doppia"); pausa(0.5); scatta("45-contatti")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Marta Prova'")).count, 2)
        XCTAssertTrue(app.staticTexts["Solo lo stesso nome"].exists, "i due Luca vanno segnalati a parte")
        XCTAssertFalse(app.staticTexts["Anna Esempio"].exists); XCTAssertFalse(app.staticTexts["Paolo Campione"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Aggiunge' AND label CONTAINS '@example.com'")).firstMatch.exists, "l'email in più si perderebbe")
        app.buttons["Unisci"].firstMatch.tap(); pausa(1); scatta("46-contatti-conferma")
        let si = app.buttons.matching(NSPredicate(format: "label == 'Unisci'")).allElementsBoundByIndex.last { $0.isHittable }
        si?.tap(); XCTAssertTrue(app.alerts["Contatto unito."].waitForExistence(timeout: 20), "l'unione non arriva in fondo"); app.alerts.buttons.firstMatch.tap(); pausa(1.5); scatta("47-contatti-uniti")
        XCTAssertFalse(app.staticTexts["Stesso numero o email"].exists); XCTAssertTrue(app.staticTexts["Solo lo stesso nome"].exists, "i due Luca non andavano toccati")
    }

    /// Fra i doppi deve comparire solo il file davvero identico; quello diverso di un byte no.
    func testFile() {
        apri(["-cartellaDiProva", "YES"]); scheda("Spazio"); cerca("altro-File e download"); XCTAssertTrue(app.staticTexts["Doppi"].waitForExistence(timeout: 15)); pausa(0.5); scatta("48-file")
        XCTAssertTrue(app.buttons["scegli-Bolletta copia.pdf"].exists); XCTAssertTrue(app.buttons["scegli-Bolletta.pdf"].exists); XCTAssertFalse(app.buttons["scegli-Quasi uguale.pdf"].exists, "un file diverso passa per doppio")
        app.buttons["scegli-Bolletta copia.pdf"].tap(); pausa(0.4); app.buttons["file-elimina"].tap(); pausa(1); scatta("49-file-conferma")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Bolletta copia.pdf'")).count > 1, "la conferma non dice quale file")
        app.buttons["Elimina"].firstMatch.tap(); XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10)); XCTAssertTrue(app.alerts.firstMatch.label.contains("Eliminati 1 file"), app.alerts.firstMatch.label)
        app.alerts.buttons.firstMatch.tap(); pausa(1.5); XCTAssertFalse(app.staticTexts["Doppi"].exists, "la copia c'è ancora")
    }

    private func indietro() { app.navigationBars.buttons.firstMatch.tap(); pausa(0.9) }
    private func cerca(_ id: String) {
        let b = app.buttons[id].firstMatch
        for k in 0..<10 where !(b.exists && b.isHittable) { k < 5 ? app.swipeUp(velocity: .slow) : app.swipeDown(velocity: .slow); pausa(0.3) }
        XCTAssertTrue(b.exists, "manca \(id)"); b.tap()
    }

    func testVideo() {
        apri(); scheda("Spazio"); XCTAssertTrue(app.buttons["categoria-video"].waitForExistence(timeout: 120)); cerca("categoria-video"); pausa(1.2)
        app.buttons["scorri-categoria"].tap(); pausa(3); scatta("41-video-mazzo"); app.buttons["chiudi"].tap(); pausa(1)
        app.buttons["casella"].firstMatch.tap(); pausa(0.4); scatta("42-video-griglia"); app.buttons["comprimi"].tap(); XCTAssertTrue(app.descendants(matching: .any)["confronto"].firstMatch.waitForExistence(timeout: 60), "manca l'anteprima della compressione"); pausa(0.5); scatta("43-comprimi")
        app.buttons["avvia-comprimi"].tap(); XCTAssertTrue(sistema.alerts.firstMatch.waitForExistence(timeout: 90), "la compressione non arriva in fondo"); conferma(); pausa(2.5); scatta("44-compresso")
    }

    func testRicordi() {
        apri(); scheda("Ricordi"); pausa(2.5); scatta("50-ricordi"); app.swipeUp(); pausa(1); scatta("51-ricordi-2"); app.swipeDown()
        tocca("mappa"); pausa(5); scatta("52-mappa"); print("SCELTA mappa: " + app.descendants(matching: .any)["mappa-registro"].firstMatch.label); let l = app.descendants(matching: .any)["luogo"].firstMatch
        XCTAssertTrue(l.waitForExistence(timeout: 10), "sulla mappa non c'è nessun luogo"); let bordi = app.frame.insetBy(dx: 4, dy: 60), visti = app.buttons.matching(identifier: "luogo").allElementsBoundByIndex.filter { bordi.contains($0.frame) }
        XCTAssertGreaterThanOrEqual(visti.count, 4, "la mappa taglia i luoghi ai bordi"); visti.first?.tap()
        XCTAssertTrue(app.buttons["luogo-scorri"].waitForExistence(timeout: 6), "toccando un luogo non si apre"); pausa(2); scatta("53-luogo"); indietro()
        let a = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'anno-'")).firstMatch; app.swipeUp(); a.tap(); pausa(3); scatta("54-anno")
        for k in 1...6 { app.swipeLeft(); pausa(1.2); scatta("54-anno-\(k)") }
    }

    func testFilm() {
        apri(); scheda("Ricordi"); tocca("film-ultimo"); pausa(2); scatta("60-film-prepara")
        XCTAssertTrue(app.buttons["salva-film"].waitForExistence(timeout: 170), "il film non si completa"); pausa(1.2); scatta("61-film")
        for k in 2...5 { pausa(3.2); scatta("61-film-\(k)") }
        app.buttons["salva-film"].tap(); XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 20)); scatta("62-film-salvato")
    }

    /// Apre uno strumento e sceglie una foto scattata uno di quei giorni. Il selettore è di Apple: scrive le date in inglese e mostra solo le foto a schermo.
    private func strumento(_ s: String, giorniFa: [Int] = []) {
        cerca("strumento-\(s)"); pausa(3)
        let tutte = app.images.matching(identifier: "PXGGridLayout-Info")
        XCTAssertTrue(tutte.firstMatch.waitForExistence(timeout: 12), "il selettore è vuoto"); scatta("69-selettore-\(s)")
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.dateFormat = "MMMM d,"
        func data(_ g: Int) -> String { f.string(from: Calendar.current.date(byAdding: .day, value: -g, to: Date())!) }
        // Le schermate di testo finte sono di questi giorni: non servono per giudicare.
        let finte = [2, 7, 12, 17, 22].map(data)
        for k in 0..<7 {
            let viste = tutte.allElementsBoundByIndex.filter(\.isHittable)
            let giusta = giorniFa.prefix(k < 3 ? 1 : 9).lazy.compactMap { g in viste.first { $0.label.contains(data(g)) } }.first ?? (giorniFa.isEmpty || k == 6 ? viste.first { v in !finte.contains { v.label.contains($0) } } : nil)
            if let g = giusta { print("SCELTA \(s): \(g.label)"); g.tap(); pausa(1.5); return }
            k < 3 ? app.swipeUp(velocity: .slow) : app.swipeDown(velocity: .slow); pausa(0.8)
        }
        XCTFail("nessuna foto adatta: " + tutte.allElementsBoundByIndex.map(\.label).joined(separator: "; "))
    }

    func testStrumenti() {
        apri(); scheda("Strumenti"); pausa(1.5); scatta("70-strumenti")
        strumento("migliora", giorniFa: [14, 10, 6]); XCTAssertTrue(attivo("salva-copia", 100), "Migliora non finisce"); pausa(0.8); scatta("71-migliora")
        // La modifica dell'originale passa dalla conferma di iOS.
        app.buttons["Modifica l'originale"].tap(); let limite = Date().addingTimeInterval(25)
        while Date() < limite, !sistema.alerts.firstMatch.exists, !app.alerts.firstMatch.exists { pausa(0.3) }
        scatta("71-migliora-modifica"); if sistema.alerts.firstMatch.exists, !app.alerts.firstMatch.exists { conferma() }
        XCTAssertTrue(app.alerts["Originale modificato"].waitForExistence(timeout: 20), "la modifica non riesce"); app.alerts.buttons.firstMatch.tap(); pausa(1)
        strumento("colora", giorniFa: [9]); XCTAssertTrue(attivo("salva-copia", 100), "Colora non finisce"); pausa(0.8); scatta("72-colora"); app.buttons["salva-copia"].tap(); XCTAssertTrue(app.alerts["Copia salvata in Foto"].waitForExistence(timeout: 15)); app.alerts.buttons.firstMatch.tap(); pausa(1)
    }

    func testSfondo() {
        apri(); scheda("Strumenti"); strumento("sfondo", giorniFa: [14, 10, 6])
        let ritaglio = app.descendants(matching: .any)["ritaglio"].firstMatch, limite = Date().addingTimeInterval(60)
        while Date() < limite, !ritaglio.exists, !app.alerts.firstMatch.exists { pausa(0.4) }
        let ok = ritaglio.exists; scatta("73-sfondo")
        // Il modello di Apple che separa i soggetti non gira nel simulatore: il ritaglio si prova su macOS (`Misura`, sfondo). Qui conta che l'errore sia comprensibile e si possa uscire.
        guard ok else {
            let a = app.alerts["Non riuscito"]; XCTAssertTrue(a.exists, "né ritaglio né messaggio"); XCTAssertTrue(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Il ritaglio non è riuscito'")).firstMatch.exists)
            print("SCELTA sfondo: il ritaglio non parte nel simulatore"); a.buttons.firstMatch.tap(); XCTAssertTrue(app.buttons["strumento-sfondo"].waitForExistence(timeout: 6)); return
        }
        app.segmentedControls.buttons["Sfocato"].tap(); pausa(0.8); scatta("76-sfondo-sfocato")
        app.buttons["Salva in Foto"].tap(); XCTAssertTrue(app.alerts["Salvata in Foto"].waitForExistence(timeout: 20), "il ritaglio non si salva"); app.alerts.buttons.firstMatch.tap()
    }

    func testTaglia() { apri(); scheda("Strumenti"); strumento("taglia"); pausa(4); scatta("74-taglia"); XCTAssertFalse(app.buttons["strumento-migliora"].isHittable, "sotto si vede la schermata Strumenti"); app.segmentedControls.buttons["Dividi"].tap(); pausa(0.8); scatta("75-dividi") }

    /// Luminosità media di una riga di sfondo in alto a sinistra, da 0 a 1.
    private func chiarore() -> Double {
        guard let c = XCUIScreen.main.screenshot().image.cgImage?.cropping(to: CGRect(x: 4, y: 330, width: 24, height: 24)) else { return 1 }
        var p = [UInt8](repeating: 0, count: 1)
        CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)?.draw(c, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Double(p[0]) / 255
    }

    private func attivo(_ id: String, _ s: Double) -> Bool {
        let fine = Date().addingTimeInterval(s)
        while Date() < fine { if app.buttons[id].exists, app.buttons[id].isEnabled { return true }; pausa(0.5) }
        return false
    }

    func testScuroEGrande() {
        // Il tema si imposta nell'app: quello del simulatore non cambia sempre in tempo, e le schermate risultavano chiare.
        let grande = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        apri(grande); pausa(2); scatta("80-casa-grande"); scheda("Spazio"); scatta("81-spazio-grande"); app.terminate()
        apri(["-tema", "scuro"]); pausa(1.5); scatta("82-casa-scura"); scheda("Spazio"); pausa(1); scatta("83-spazio-scuro"); scheda("Strumenti"); scatta("84-strumenti-scuro"); scheda("Ricordi"); pausa(1.5); scatta("85-ricordi-scuro")
        XCTAssertLessThan(chiarore(), 0.5, "il tema scuro non è attivo")
    }
}
