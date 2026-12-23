import Foundation
import Testing
@testable import Nucleo

@Suite struct ProveRegistro {
    @Test func scriveERilegge() throws {
        let u = fileTemporaneo()
        let r = Registro(url: u)
        try r.aggiungi([Data([1, 2, 3]), Data([4])])
        try r.aggiungi(Data([5, 6]))
        #expect(Registro(url: u).leggi() == [Data([1, 2, 3]), Data([4]), Data([5, 6])])
    }

    @Test func codaRovinataPersaDaSola() throws {
        let u = fileTemporaneo()
        do { try Registro(url: u).aggiungi([Data("uno".utf8), Data("due".utf8), Data("tre".utf8)]) }
        let intero = try Data(contentsOf: u)
        // L'app si chiude in ogni punto possibile della scrittura.
        for taglio in 4..<intero.count {
            try intero.prefix(taglio).write(to: u)
            let r = Registro(url: u)
            let letti = r.leggi().map { String(decoding: $0, as: UTF8.self) }
            #expect(["uno", "due", "tre"].starts(with: letti))
            try r.aggiungi(Data("dopo".utf8))
            #expect(Registro(url: u).leggi().map { String(decoding: $0, as: UTF8.self) } == letti + ["dopo"])
        }
    }

    @Test func fileEstraneoNonSovrascritto() throws {
        let u = fileTemporaneo()
        try Data("non sono un registro".utf8).write(to: u)
        #expect(Registro(url: u).leggi().isEmpty)
        #expect(FileManager.default.fileExists(atPath: u.path + ".illeggibile"))
    }
}

@Suite struct ProveDecisioni {
    @Test func cestinoEAnnulla() {
        let u = fileTemporaneo()
        let a = ArchivioDecisioni(url: u)
        a.decidi("a", .elimina); a.decidi("b", .tieni); a.decidi([("c", .tieni), ("d", .elimina), ("e", .elimina)]); a.decidi("a", .tieni)
        #expect(a.cestino == ["d", "e"])
        #expect(a.annulla() == ["a"]); #expect(a.cestino == ["d", "e", "a"])
        #expect(Set(a.annulla()) == ["c", "d", "e"]); #expect(a.cestino == ["a"])
        #expect(a.scelta("c") == .nessuna)
        let b = ArchivioDecisioni(url: u)
        #expect(b.cestino == ["a"]); #expect(b.scelta("b") == .tieni); #expect(!b.annullabile)
    }

    @Test func dimenticaTogliePassi() {
        let a = ArchivioDecisioni(url: fileTemporaneo())
        a.decidi([("x", .elimina), ("y", .tieni)]); a.decidi("z", .elimina)
        a.dimentica(["x", "z"])
        #expect(a.cestino.isEmpty); #expect(a.annulla() == ["y"]); #expect(!a.annullabile)
    }

    @Test func casualeCoerente() {
        // Migliaia di gesti a caso: lo stato su disco deve essere sempre uguale a quello in memoria.
        let u = fileTemporaneo()
        var c = Caso(seme: 5)
        var a = ArchivioDecisioni(url: u)
        var modello: [String: Scelta] = [:], storia: [[String: Scelta]] = []
        for k in 0..<6_000 {
            if Int.random(in: 0..<5, using: &c) == 0, a.annullabile, let p = storia.popLast() { a.annulla(); modello = p }
            else {
                storia.append(modello)
                if storia.count > 500 { storia.removeFirst() }
                let id = "f\(Int.random(in: 0..<60, using: &c))", s = Scelta(rawValue: UInt8.random(in: 0...3, using: &c))!
                a.decidi(id, s); modello[id] = s == .nessuna ? nil : s
            }
            if k % 1_500 == 1_499 { a = ArchivioDecisioni(url: u); storia = [] }
            #expect(a.scelte.mapValues(\.scelta) == modello)
        }
        #expect(Set(a.cestino) == Set(modello.filter { $0.value == .elimina }.keys))
        #expect(a.cestino.count == Set(a.cestino).count)
    }
}

@Suite struct ProveImpronta {
    @Test func proiezioneFedele() {
        var peggiore = 0.0
        for k in 0..<60 {
            let r = Double(k) / 60
            let x = vettore(UInt64(k + 1)), y = vettore(UInt64(k + 1), rumore: r, seme: 9)
            let vero = zip(x, y).reduce(0.0) { $0 + Double($1.0 * $1.1) } / (x.reduce(0.0) { $0 + Double($1 * $1) } * y.reduce(0.0) { $0 + Double($1 * $1) }).squareRoot()
            let nostro = Double(Impronta(originale: x)!.somiglianza(Impronta(originale: y)!))
            peggiore = max(peggiore, abs(vero - nostro) / max(0.02, 1 - vero * vero))
        }
        // L'errore si riduce proprio dove conta, cioè fra foto quasi uguali.
        #expect(peggiore < 0.25, "errore \(peggiore)")
    }

    @Test func analisiSuDisco() {
        let u = fileTemporaneo()
        var x = analisi(3); x.servizio = true; x.volti = 4; x.occhi = 0.25; x.centroX = 0.8
        do { let a = ArchivioAnalisi(url: u); a.salva([("a", x), ("b", analisi(4))]); a.salvaPesi([("a", Peso(byte: 123_456_789, movimento: 5, ricevuta: true))]); a.salvaImpronteFile([("a", "ff00")]); a.dimentica(["b"]) }
        let b = ArchivioAnalisi(url: u)
        #expect(b.analisi["a"] == x); #expect(b.analisi["b"] == nil); #expect(b.pesi["a"] == Peso(byte: 123_456_789, movimento: 5, ricevuta: true)); #expect(b.impronteFile["a"] == "ff00")
    }
}

@Suite struct ProveSimili {
    @Test func scattiVicini() {
        let v = [Voce(id: "1", data: giorno(2026, 8, 1, 10, 0, 0)), Voce(id: "2", data: giorno(2026, 8, 1, 10, 0, 1)), Voce(id: "3", data: giorno(2026, 8, 1, 10, 0, 3)),
                 Voce(id: "4", data: giorno(2026, 8, 1, 10, 0, 5))]
        let a = ["1": analisi(1), "2": analisi(1, rumore: 0.3, seme: 2) { $0.nitidezza = 0.95 }, "3": analisi(1, rumore: 0.3, seme: 3), "4": analisi(77)]
        let g = Simili.gruppi(v, a)
        #expect(g.count == 1); #expect(g[0].voci == ["1", "2", "3"]); #expect(g[0].migliore == "2"); #expect(g[0].motivi == [.nitida])
        #expect(!g[0].stessaImmagine)
    }

    @Test func stessaSomiglianzaMaLontanaNelTempo() {
        // La stessa spiaggia un anno dopo non è una copia.
        let v = [Voce(id: "1", data: giorno(2025, 8, 1)), Voce(id: "2", data: giorno(2026, 8, 1))]
        #expect(Simili.gruppi(v, ["1": analisi(1), "2": analisi(1, rumore: 0.35, seme: 2)]).isEmpty)
        // La stessa immagine riscaricata dalla chat sì.
        let g = Simili.gruppi(v, ["1": analisi(1), "2": analisi(1, rumore: 0.08, seme: 2)])
        #expect(g.count == 1); #expect(g[0].stessaImmagine)
    }

    @Test func pagineDiAppuntiNonSonoCopie() {
        let v = (0..<6).map { Voce(id: "p\($0)", data: giorno(2026, 5, 3, 9, 0, $0 * 4)) }
        var a: [String: Analisi] = [:]
        for (i, x) in v.enumerated() { a[x.id] = analisi(9, rumore: 0.25, seme: UInt64(i + 1)) { $0.servizio = true; $0.firma = UInt64(i) &* 0x1234_5678_9ABC_DEF1 } }
        #expect(Simili.gruppi(v, a).isEmpty)
        for x in v { a[x.id]!.servizio = false }
        #expect(Simili.gruppi(v, a).count == 1)
    }

    @Test func nienteCatene() {
        // Una panoramica fatta girando su se stessi: ogni foto somiglia alla successiva, la prima non alla dodicesima.
        let x = vettore(1), y = vettore(2)
        var v: [Voce] = [], a: [String: Analisi] = [:]
        for i in 0..<12 {
            let k = Float(i) / 11 * .pi / 2
            v.append(Voce(id: String(format: "%02d", i), data: giorno(2026, 6, 1, 18, 0, i * 2)))
            var s = analisi(1); s.impronta = Impronta(originale: zip(x, y).map { $0 * cos(k) + $1 * sin(k) }); s.firma = UInt64(i) &* 0x0F0F_1234_5678_9ABC
            a[v[i].id] = s
        }
        let g = Simili.gruppi(v, a)
        #expect(!g.isEmpty)
        #expect(g.allSatisfy { $0.voci.count <= 7 }, "gruppi: \(g.map(\.voci.count))")
        for k in g { #expect(a[k.voci.first!]!.impronta!.somiglianza(a[k.voci.last!]!.impronta!) > 0.6) }
    }

    @Test func occhiChiusiPerdono() {
        let v = [Voce(id: "a", data: giorno(2026, 1, 1)), Voce(id: "b", data: giorno(2026, 1, 1))]
        let g = [(v[0], analisi(1) { $0.volti = 3; $0.occhi = 0.1; $0.qualitaVolti = 0.6; $0.nitidezza = 0.9; $0.estetica = 0.4 }),
                 (v[1], analisi(1) { $0.volti = 3; $0.occhi = 0.9; $0.qualitaVolti = 0.55; $0.nitidezza = 0.7; $0.estetica = 0.3 })]
        let (m, perche) = Migliore.scegli(g)
        #expect(m == "b"); #expect(perche.contains(.occhiAperti))
        var p = v[0]; p.tratti = .preferita
        #expect(Migliore.scegli([(p, g[0].1), g[1]]).0 == "a")
    }

    @Test func originaleBatteCopiaRicompressa() {
        let o = Voce(id: "o", data: giorno(2026, 1, 1)), c = Voce(id: "c", data: giorno(2026, 1, 2), tratti: .ricevuta, larghezza: 1600, altezza: 1200)
        let (m, perche) = Migliore.scegli([(o, analisi(1) { $0.estetica = 0.2 }), (c, analisi(1) { $0.estetica = 0.5; $0.nitidezza = 0.9 })])
        #expect(m == "o"); #expect(perche.first == .risoluzione)
    }

    @Test func librerieGrandi() {
        // Dodicimila foto: 3000 momenti, un terzo con più scatti.
        var v: [Voce] = [], a: [String: Analisi] = [:], attesi = 0
        var t = giorno(2020, 1, 1).timeIntervalSince1970
        for m in 0..<3_000 {
            t += 40_000
            let scatti = m % 3 == 0 ? 10 : 1
            if scatti > 1 { attesi += 1 }
            for s in 0..<scatti {
                let id = "\(m)-\(s)"
                v.append(Voce(id: id, data: Date(timeIntervalSince1970: t + Double(s) * 2)))
                var x = Analisi(modifica: Date()); x.impronta = Impronta(originale: vettore(UInt64(m + 1), rumore: s == 0 ? 0 : 0.25, seme: UInt64(s), lati: 128)); x.firma = UInt64(m) &* 0x9E37_79B9_7F4A_7C15
                a[id] = x
            }
        }
        let inizio = Date()
        let g = Simili.gruppi(v, a)
        let secondi = Date().timeIntervalSince(inizio)
        print("\(v.count) foto confrontate in \(secondi) s, \(g.count) gruppi")
        #expect(g.count == attesi); #expect(g.allSatisfy { $0.voci.count == 10 })
        #expect(secondi < 20)
    }
}

/// Impronte calcolate da Vision su 106 immagini vere (azione Misura): le soglie devono reggere su queste, non su numeri inventati.
@Suite struct ProveImpronteVere {
    struct Riga: Decodable { var nome: String, v: String, firma: String, servizio: Bool, nitidezza: Float, estetica: Float, contrasto: Float, luce: Float }
    static let righe: [Riga] = try! JSONDecoder().decode([Riga].self, from: Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Dati/impronte-vere.json")))
    static let analisi: [String: Analisi] = Dictionary(uniqueKeysWithValues: righe.map { r in
        var a = Analisi(modifica: .distantPast)
        a.impronta = Impronta(v: Data(base64Encoded: r.v)!.map { Int8(bitPattern: $0) }); a.firma = UInt64(r.firma)!
        a.servizio = r.servizio; a.nitidezza = r.nitidezza; a.estetica = r.estetica; a.contrasto = r.contrasto; a.luce = r.luce
        return (r.nome, a)
    })
    /// Quale scena ritrae: due immagini con la stessa scena possono stare insieme, le altre mai.
    static func scena(_ n: String) -> String {
        if n.hasPrefix("simile") { return String(n.prefix(7)) }
        return ["IMG-20260912-WA0007": "mese12", "bianconero": "giorno4", "sfocata": "mese10", "buia": "mese11"][n] ?? n.replacingOccurrences(of: " copia.*", with: "", options: .regularExpression)
    }
    /// `passo`: secondi fra una foto e la successiva. Gli scatti simili sono sempre a due secondi fra loro.
    static func libreria(passo: Double) -> [Voce] {
        var t = giorno(2026, 1, 1).timeIntervalSince1970, ultima = ""
        return righe.map { r in
            t += r.nome.hasPrefix("simile") && scena(r.nome) == ultima ? 2 : passo
            ultima = scena(r.nome)
            return Voce(id: r.nome, data: Date(timeIntervalSince1970: t), tratti: r.nome.hasPrefix("schermata") ? .screenshot : [])
        }
    }

    @Test(arguments: [86_400.0, 3_600, 60, 20])
    func maiFotoDiverseInsieme(passo: Double) {
        let v = Self.libreria(passo: passo)
        for s in [Severita.prudente, .equilibrata] {
            let g = Simili.gruppi(v, Self.analisi, severita: s)
            for k in g { #expect(Set(k.voci.map(Self.scena)).count == 1 || k.voci.allSatisfy { $0.hasPrefix("schermata") }, "passo \(passo): \(k.voci)") }
            for n in 0..<3 { #expect(g.contains { $0.voci.filter { $0.hasPrefix("simile\(n)") }.count >= 3 }, "passo \(passo), \(s): manca la serie \(n)") }
        }
        let mappa = Dictionary(uniqueKeysWithValues: v.map { ($0.id, $0) })
        let via = Simili.gruppi(v, Self.analisi).filter { !$0.voci[0].hasPrefix("schermata") }.flatMap { $0.superflue { mappa[$0] } }
        #expect(via.count <= 16, "proposte: \(via)")
    }

    /// Fotogrammi di sette video veri (azione Scene), con persone e animali che si muovono. Campione piccolo: serve ad accorgersi di un peggioramento.
    @Test func raffiche() {
        struct Fotogramma: Decodable { var nome: String, v: String, firma: String }
        let f = try! JSONDecoder().decode([Fotogramma].self, from: Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Dati/raffiche-vere.json")))
        var v: [Voce] = [], a: [String: Analisi] = [:]
        for x in f {
            let p = x.nome.dropFirst(5).split(separator: "-").map { Double($0)! }
            v.append(Voce(id: x.nome, data: Date(timeIntervalSince1970: 1_700_000_000 + p[0] * 86_400 + p[1])))
            var y = Analisi(modifica: .distantPast); y.impronta = Impronta(v: Data(base64Encoded: x.v)!.map { Int8(bitPattern: $0) }); y.firma = UInt64(x.firma)!; y.nitidezza = 0.7; a[x.nome] = y
        }
        let g = Simili.gruppi(v, a)
        // I primi due video riprendono la stessa strada lo stesso giorno: fra loro possono somigliarsi.
        func scena(_ n: String) -> String { let s = String(n.prefix(7)); return s == "scena01" ? "scena00" : s }
        for k in g { #expect(Set(k.voci.map(scena)).count == 1, "\(k.voci)") }
        func insieme(_ x: String, _ y: String) -> Bool { g.contains { $0.voci.contains(x) && $0.voci.contains(y) } }
        let scene = Set(v.map { String($0.id.prefix(7)) }).sorted(), presi = scene.filter { insieme("\($0)-0", "\($0)-1") }
        print("raffiche: a un secondo insieme \(presi.count) su \(scene.count); gruppi \(g.map(\.voci))")
        #expect(presi.count == scene.count)
    }

    /// Nel film ogni scena compare una volta sola, con l'analisi e anche senza.
    @Test func filmSenzaRipetizioni() {
        let v = Self.libreria(passo: 3_600).filter { $0.tratti.isEmpty }
        let f = Montaggio.scegli(v, Self.analisi, quante: 200)
        for n in 0..<3 { #expect(f.filter { $0.hasPrefix("simile\(n)") }.count == 1, "serie \(n): \(f.filter { $0.hasPrefix("simile\(n)") })") }
        #expect(Set(f.map(Self.scena)).count >= f.count - 1); #expect(f.count > 70, "\(f.count)")
        #expect(Montaggio.scegli(v, [:], quante: 200).filter { $0.hasPrefix("simile") }.count == 3)
    }

    /// Impronte tutte uguali, come succede nel simulatore: nessun gruppo, invece di uno solo con tutta la libreria.
    @Test func impronteInutilizzabili() {
        let v = Self.libreria(passo: 86_400), base = vettore(5)
        let a = Self.analisi.mapValues { x in var y = x; let r = vettore(x.firma % 9_973, rumore: 0); y.impronta = Impronta(originale: zip(base, r).map { $0 + 0.12 * $1 }); return y }
        #expect(Simili.gruppi(v, a).isEmpty)
        #expect(!Simili.gruppi(v, Self.analisi).isEmpty)
    }
}

@Suite struct ProveGriglia {
    private func pagina(_ parole: [Int], fondo: UInt8 = 250) -> Griglia {
        let r = 208; var c = [UInt8](repeating: fondo, count: r * Griglia.colonne * 3)
        for (i, w) in parole.enumerated() { for y in (20 + i * 9)..<(23 + i * 9) { for x in 6..<(6 + w) { for k in 0..<3 { c[(y * Griglia.colonne + x) * 3 + k] = 140 } } } }
        return Griglia(celle: c, righe: r)!
    }

    @Test func pagineQuasiUguali() {
        let a = pagina([60, 40, 71, 30])
        #expect(a.stessa(a, schermata: true)); #expect(!a.stessa(pagina([60, 40, 71, 45]), schermata: true), "una riga più lunga"); #expect(!a.stessa(pagina([60, 40, 71, 30, 20]), schermata: true), "un messaggio in più")
        #expect(!a.stessa(pagina([60, 40, 71, 30], fondo: 235), schermata: true), "sfondo diverso")
        var ora = a.celle; for i in 0..<(6 * Griglia.colonne * 3) { ora[i] = 90 }
        let b = Griglia(celle: ora, righe: a.righe)!
        #expect(a.stessa(b, schermata: true), "cambia solo l'ora"); #expect(!a.stessa(b, schermata: false))
        var rumore = Caso(seme: 4); let jpeg = Griglia(celle: a.celle.map { UInt8(clamping: Int($0) + Int.random(in: -4...4, using: &rumore)) }, righe: a.righe)!
        #expect(a.stessa(jpeg, schermata: false), "stessa immagine ricompressa")
    }

    @Test func verificaDivideLePagine() async {
        let g = [Gruppo(voci: ["a", "b", "c"], migliore: "a", stessaImmagine: true), Gruppo(voci: ["x", "y"], migliore: "x", stessaImmagine: true), Gruppo(voci: ["p", "q"], migliore: "p")]
        let t = ["a": pagina([60, 40]), "b": pagina([60, 40]), "c": pagina([20, 70]), "x": pagina([10]), "y": pagina([80, 80, 80])]
        let e = await Simili.verifica(g, pagina: { "abc".contains($0) }, schermata: { _ in false }) { t[$0] }
        #expect(e.map(\.voci) == [["a", "b"], ["x", "y"], ["p", "q"]]); #expect(e.map(\.stessaImmagine) == [true, false, false])
        // Senza l'immagine non si afferma niente.
        #expect(await Simili.verifica(Array(g.prefix(2)), pagina: { "abc".contains($0) }, schermata: { _ in false }) { _ in nil }.map(\.stessaImmagine) == [false])
    }
}

@Suite struct ProvePixel {
    func scena(_ w: Int, _ h: Int, sfoca r: Int = 0, mosso: Int = 0, sfondo: Bool = false) -> [UInt8] {
        var c = Caso(seme: 11)
        var y = [Float](repeating: 128, count: w * h)
        for _ in 0..<60 {
            let x0 = Int.random(in: 0..<w, using: &c), y0 = Int.random(in: 0..<h, using: &c), l = Int.random(in: 20..<90, using: &c), v = Float.random(in: 10...245, using: &c)
            for q in y0..<min(h, y0 + l) { for p in x0..<min(w, x0 + l) { y[q * w + p] = v } }
        }
        func media(_ z: [Float], _ rx: Int, _ ry: Int) -> [Float] {
            var o = z
            for q in 0..<h { for p in 0..<w {
                var s: Float = 0, n: Float = 0
                for b in max(0, q - ry)...min(h - 1, q + ry) { for a in max(0, p - rx)...min(w - 1, p + rx) { s += z[b * w + a]; n += 1 } }
                o[q * w + p] = s / n
            } }
            return o
        }
        if r > 0 {
            let m = media(media(y, r, r), r, r)
            // Ritratto: lo sfondo è sfocato, il soggetto al centro no.
            if sfondo { for q in 0..<h { for p in 0..<w where !(p > w / 3 && p < 2 * w / 3 && q > h / 3) { y[q * w + p] = m[q * w + p] } } } else { y = m }
        }
        if mosso > 0 { y = media(y, mosso, 0) }
        return y.map { UInt8(max(0, min(255, $0))) }
    }

    @Test func nitidezzaOrdinata() {
        let (w, h) = (240, 180)
        func n(_ y: [UInt8]) -> Float { Pixel.misura(y, larghezza: w, altezza: h)!.nitidezza }
        let netta = n(scena(w, h)), ritratto = n(scena(w, h, sfoca: 5, sfondo: true)), poco = n(scena(w, h, sfoca: 1)), tanto = n(scena(w, h, sfoca: 5)), mossa = n(scena(w, h, mosso: 7))
        print("netta \(netta) ritratto \(ritratto) leggera \(poco) sfocata \(tanto) mossa \(mossa)")
        #expect(netta > 0.6); #expect(ritratto > 0.5); #expect(poco > tanto); #expect(tanto < 0.1); #expect(mossa < 0.35)
    }

    @Test func buiaVuotaEFirma() {
        for (livello, atteso) in [(UInt8(2), Analisi.Difetto.buia), (128, .vuota), (254, .bruciata)] {
            let m = Pixel.misura([UInt8](repeating: livello, count: 100 * 100), larghezza: 100, altezza: 100)!
            var a = Analisi(modifica: Date()); a.nitidezza = m.nitidezza; a.luce = m.luce; a.neri = m.neri; a.bianchi = m.bianchi; a.contrasto = m.contrasto
            #expect(a.difetto == atteso, "livello \(livello)")
        }
        let y = scena(240, 180)
        let z = y.map { UInt8(max(0, min(255, Int($0) + 4))) }
        #expect((Pixel.misura(y, larghezza: 240, altezza: 180)!.firma ^ Pixel.misura(z, larghezza: 240, altezza: 180)!.firma).nonzeroBitCount <= 2)
        #expect(Pixel.misura([1, 2], larghezza: 1, altezza: 2) == nil)
    }
}

@Suite struct ProveGusti {
    func esempi(_ n: Int, coerente: Double, seme: UInt64) -> [Gusti.Esempio] {
        var c = Caso(seme: seme)
        return (0..<n).map { i in
            let meme = Bool.random(using: &c)
            // I meme vengono eliminati, i paesaggi tenuti, con qualche eccezione.
            let base: UInt64 = meme ? UInt64.random(in: 1...3, using: &c) : UInt64.random(in: 50...55, using: &c)
            let e = Double.random(in: 0..<1, using: &c) < coerente ? meme : !meme
            return .init(voce: Voce(id: "\(i)", data: giorno(2026, 3, 1), tratti: meme ? .ricevuta : []), analisi: analisi(base, rumore: 0.5, seme: UInt64(i) + 1000 * seme), eliminata: e,
                         quando: giorno(2026, 6, 1).addingTimeInterval(Double(i) * 60))
        }
    }

    @Test func imparaSoloSeSicuro() {
        #expect(Gusti(esempi(50, coerente: 1, seme: 1)) == nil)
        let g = Gusti(esempi(300, coerente: 0.97, seme: 2))
        #expect(g != nil)
        guard let g else { return }
        let nuove = esempi(400, coerente: 1, seme: 3)
        let a = Dictionary(uniqueKeysWithValues: nuove.map { ($0.voce.id, $0.analisi!) })
        let proposte = Set(g.proposte(nuove.map(\.voce), a))
        let giuste = nuove.filter { proposte.contains($0.voce.id) && $0.eliminata }.count
        print("proposte \(proposte.count), giuste \(giuste), precisione dichiarata \(g.precisione)")
        #expect(proposte.count > 80); #expect(Double(giuste) / Double(proposte.count) > 0.9)
    }

    @Test func scelteACasoNessunConsiglio() {
        var muti = 0
        for s in 1...20 where Gusti(esempi(240, coerente: 0.5, seme: UInt64(s) + 40)) == nil { muti += 1 }
        #expect(muti >= 19, "zitto \(muti) volte su 20")
    }

    @Test func maiUnaPreferita() {
        guard let g = Gusti(esempi(300, coerente: 1, seme: 4)) else { Issue.record("doveva imparare"); return }
        let v = Voce(id: "p", data: giorno(2026, 3, 1), tratti: [.ricevuta, .preferita])
        #expect(g.proposte([v], ["p": analisi(1)]).isEmpty)
    }
}

@Suite struct ProveRaccolte {
    @Test func fasce() {
        let v = [Voce(id: "a", data: giorno(2026, 8, 31, 23, 59), byte: 10), Voce(id: "b", data: giorno(2026, 9, 1, 0, 1), byte: 5), Voce(id: "c", data: giorno(2026, 8, 1), tratti: .screenshot, byte: 7), Voce(id: "d")]
        let f = Raccolte.fasce(v, scelte: { $0 == "b" ? .tieni : $0 == "a" ? .dopo : .nessuna }, analisi: [:], calendario: roma)
        #expect(f.map(\.mese) == [Mese(anno: 2026, mese: 9), Mese(anno: 2026, mese: 8)])
        #expect(f[0].finita); #expect(f[1].voci == ["c", "a"]); #expect(f[1].byte == 17); #expect(f[1].decise == 0); #expect(f[1].copertina == "a"); #expect(f[1].pesoEsatto)
    }

    @Test func questoGiorno() {
        let v = [Voce(id: "24", data: giorno(2024, 12, 23)), Voce(id: "oggi", data: giorno(2026, 12, 23)), Voce(id: "25b", data: giorno(2025, 12, 23, 20)), Voce(id: "25a", data: giorno(2025, 12, 23, 8)), Voce(id: "no", data: giorno(2025, 12, 24)),
                 Voce(id: "bis", data: giorno(2024, 2, 29))]
        let g = Raccolte.inQuestoGiorno(v, oggi: giorno(2026, 12, 23), calendario: roma)
        #expect(g.map(\.anno) == [2025, 2024]); #expect(g[0].voci.map(\.id) == ["25a", "25b"])
        #expect(Raccolte.inQuestoGiorno(v, oggi: giorno(2026, 2, 28), calendario: roma).first?.voci.first?.id == "bis")
        #expect(Raccolte.inQuestoGiorno(v, oggi: giorno(2028, 2, 28), calendario: roma).isEmpty)
    }

    @Test func aCasoVario() {
        // Un mese con mille foto e undici con dieci: il mese grande non deve prendersi tutto.
        var v = (0..<1000).map { Voce(id: "g\($0)", data: giorno(2026, 8, 1)) }
        for m in 1...7 { v += (0..<10).map { Voce(id: "m\(m)-\($0)", data: giorno(2026, m, 1)) } }
        let x = Raccolte.aCaso(v, quante: 30, scelte: { $0 == "m1-0" ? .tieni : .nessuna }, calendario: roma, seme: 3)
        #expect(x.count == 30); #expect(Set(x).count == 30); #expect(!x.contains("m1-0")); #expect(x.filter { $0.hasPrefix("m") }.count >= 8)
        #expect(Raccolte.aCaso(v, quante: 30, scelte: { _ in .tieni }, calendario: roma, seme: 3).isEmpty)
        #expect(Raccolte.aCaso(v, quante: 5_000, scelte: { _ in .nessuna }, calendario: roma, seme: 3).count == v.count)
    }

    @Test func serie() {
        var s = Serie()
        s.completa(giorno(2026, 3, 28), roma); s.completa(giorno(2026, 3, 28, 22), roma); s.completa(giorno(2026, 3, 29), roma)
        #expect(s.giorni == 2); #expect(s.attuale(giorno(2026, 3, 30), roma) == 2); #expect(s.attuale(giorno(2026, 3, 31), roma) == 0)
        #expect(s.attuale(giorno(2026, 3, 31), roma, vuoto: { _ in true }) == 2)
        s.completa(giorno(2026, 4, 5), roma); #expect(s.giorni == 1); #expect(s.record == 2)
    }

    @Test func formati() {
        #expect(Formati.byte(0) == "0 byte"); #expect(Formati.byte(1_800_000_000) == "1,8 GB"); #expect(Formati.byte(412_000_000) == "412 MB")
        #expect(Formati.byte(999_600_000) == "1 GB"); #expect(Formati.byte(2_000_000) == "2 MB"); #expect(Formati.byte(120_400_000_000) == "120 GB"); #expect(Formati.byte(10_000_000_000) == "10 GB")
        #expect(Formati.numero(1234) == "1234"); #expect(Formati.numero(12345) == "12.345"); #expect(Formati.numero(1_234_567) == "1.234.567")
        #expect(Formati.durata(65.4) == "1:05"); #expect(Formati.durata(3_725) == "1:02:05"); #expect(Formati.elementi(foto: 1, video: 2) == "1 foto e 2 video")
    }

    @Test func annataELuoghi() {
        var v = (0..<10).map { Voce(id: "t\($0)", data: giorno(2026, 8, 3 + $0, 18), latitudine: 38.67, longitudine: 15.89) }
        v += [Voce(id: "s", data: giorno(2026, 1, 1), tratti: .screenshot), Voce(id: "x", data: giorno(2025, 1, 1)), Voce(id: "r", data: giorno(2026, 5, 1, 9), latitudine: 41.9, longitudine: 12.49), Voce(id: "z", data: giorno(2026, 5, 1, 9), latitudine: 0, longitudine: 0)]
        let a = Annata(anno: 2026, voci: v, analisi: [:], calendario: roma)!
        #expect(a.foto == 13); #expect(a.meseTop == 8); #expect(a.oraTop == 18); #expect(a.serieGiorni == 10); #expect(a.luoghi == 2); #expect(a.luogoPrincipale?.quante == 10); #expect(!a.migliori.contains("s"))
        #expect(Annata(anno: 2019, voci: v, analisi: [:], calendario: roma) == nil)
        // A cavallo del bordo di una cella resta un solo segnaposto.
        let bordo = [Voce(id: "1", latitudine: 9.999, longitudine: 9.999), Voce(id: "2", latitudine: 10.001, longitudine: 10.001)]
        #expect(Luoghi.raggruppa(bordo, gradi: 1).count == 1)
    }
}

@Suite struct ProveMontaggio {
    @Test func varieta() {
        // Dieci scatti bellissimi della stessa cosa e cinque discreti di cose diverse.
        var v: [Voce] = [], a: [String: Analisi] = [:]
        for i in 0..<10 { v.append(Voce(id: "u\(i)", data: giorno(2026, 8, 1, 10, 0, i))); a["u\(i)"] = analisi(1, rumore: 0.2, seme: UInt64(i)) { $0.estetica = 0.8 } }
        for i in 0..<5 { v.append(Voce(id: "d\(i)", data: giorno(2026, 8, 2 + i))); a["d\(i)"] = analisi(UInt64(i + 10)) { $0.estetica = 0.3 } }
        let x = Montaggio.scegli(v, a, quante: 6)
        #expect(x.filter { $0.hasPrefix("d") }.count == 5)
        #expect(x == x.sorted { p, q in v.first { $0.id == p }!.data! < v.first { $0.id == q }!.data! })
    }

    @Test func tagliSuiBattiti() {
        let b = (0..<200).map { Double($0) * 0.5 }
        let t = Montaggio.tagli(battiti: b, video: [false, true, false])
        #expect(t.count == 3); #expect(t[0].durata == 1.5); #expect(t[1].durata == 2.5); #expect(t[2].inizio == 4)
        #expect(Montaggio.tagli(battiti: [], video: [false, false]).last!.fine > 2)
    }

    @Test func trovaIlTempo() {
        // Colpi a 100 al minuto con un po' di rumore.
        var c = Caso(seme: 8)
        let passo = 0.01
        let e = (0..<3_000).map { i -> Float in
            let fase = (Double(i) * passo).truncatingRemainder(dividingBy: 0.6)
            return Float(exp(-fase * 18)) + Float.random(in: 0...0.08, using: &c)
        }
        let b = Montaggio.battiti(energia: e, passo: passo)
        #expect(b.count > 40)
        let d = zip(b.dropFirst(), b).map { $0 - $1 }.sorted()
        #expect(abs(d[d.count / 2] - 0.6) < 0.03, "mediana \(d[d.count / 2])")
    }
}

@Suite struct ProveContatti {
    @Test func numeri() {
        #expect(Contatti.numero("+39 333 123 4567") == Contatti.numero("0039 3331234567")); #expect(Contatti.numero("333-1234567") == Contatti.numero("+393331234567"))
        #expect(Contatti.numero("112") == nil); #expect(Contatti.numero("+1 212 555 0100") != Contatti.numero("212 555 0100"))
    }

    @Test func doppioni() {
        let p = [Persona(id: "1", nome: "Marco", cognome: "Rossi", telefoni: ["+39 333 1234567"]), Persona(id: "2", nome: "Marco", telefoni: ["3331234567"], email: ["m@x.it"]),
                 Persona(id: "3", nome: "Mamma", cognome: "Casa", telefoni: ["0966 123456"]), Persona(id: "4", nome: "Papà", cognome: "Lavoro", telefoni: ["0966123456"]),
                 Persona(id: "5", nome: "Anna", cognome: "Bianchi", telefoni: ["3471111111"]), Persona(id: "6", nome: "Bianchi", cognome: "Anna", telefoni: ["3472222222"]),
                 Persona(id: "7", nome: "Marco"), Persona(id: "8", nome: "Marco")]
        let d = Contatti.doppioni(p)
        #expect(d.count == 2)
        #expect(d[0].certezza == .certo); #expect(Set(d[0].persone.map(\.id)) == ["1", "2"])
        #expect(d[1].certezza == .soloNome); #expect(Set(d[1].persone.map(\.id)) == ["5", "6"])
        let m = Contatti.mancanti(d[0])
        #expect(m.telefoni.isEmpty)
        #expect(m.email == ["m@x.it"] || d[0].persone[0].id == "2")
    }

    /// Una scheda senza nome con i numeri di due persone non deve unirle fra loro.
    @Test func nientePonti() {
        let p = [Persona(id: "a", nome: "Marco", cognome: "Rossi", telefoni: ["3331111111"]), Persona(id: "x", telefoni: ["3331111111", "3332222222"]), Persona(id: "b", nome: "Luca", cognome: "Verdi", telefoni: ["3332222222"])]
        for ordine in [[0, 1, 2], [2, 1, 0], [1, 0, 2], [0, 2, 1], [1, 2, 0], [2, 0, 1]] {
            for d in Contatti.doppioni(ordine.map { p[$0] }) { let i = Set(d.persone.map(\.id)); #expect(!(i.contains("a") && i.contains("b")), "\(i)") }
        }
    }

    @Test func fileDoppi() {
        let f = [Documento(percorso: "/a/tesi copia.pdf", nome: "tesi copia.pdf", byte: 9, modificato: giorno(2026, 1, 1)), Documento(percorso: "/a/tesi.pdf", nome: "tesi.pdf", byte: 9, modificato: giorno(2026, 1, 2)),
                 Documento(percorso: "/a/altro.pdf", nome: "altro.pdf", byte: 9, modificato: giorno(2026, 1, 2)), Documento(percorso: "/a/v1", nome: "v1", byte: 0, modificato: Date()), Documento(percorso: "/a/v2", nome: "v2", byte: 0, modificato: Date())]
        let d = Documenti.doppi(f, inizio: { _ in "x" }, completa: { $0.nome.hasPrefix("tesi") ? "T" : "A" })
        #expect(d.count == 1); #expect(d[0].map(\.nome) == ["tesi.pdf", "tesi copia.pdf"])
    }

    @Test func copieIdentiche() {
        let v = [Voce(id: "a", data: giorno(2026, 2, 2), byte: 100), Voce(id: "b", data: giorno(2026, 1, 1), larghezza: 3024, altezza: 4032, byte: 100), Voce(id: "c", byte: 100), Voce(id: "d", larghezza: 10, altezza: 10, byte: 100), Voce(id: "e")]
        let c = Copie.candidate(v)
        #expect(c.count == 1); #expect(Set(c[0].map(\.id)) == ["a", "b", "c"]); #expect(Copie.gruppo(c[0]).migliore == "b")
    }
}

@Suite struct ProveCorrezioni {
    /// Cambiare idea dal riepilogo non deve confondere "annulla" nel mazzo.
    @Test func correggereNonEUnGesto() {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: u) }
        let a = ArchivioDecisioni(url: u)
        a.decidi("1", .elimina); a.decidi("2", .elimina); a.correggi(["1"], .tieni)
        #expect(a.cestino == ["2"]); #expect(a.annulla() == ["2"]); #expect(a.scelta("1") == .tieni); #expect(a.annulla() == ["1"]); #expect(a.scelta("1") == .nessuna)
        a.decidi("3", .elimina); a.correggi(["3"], .tieni)
        #expect(ArchivioDecisioni(url: u).scelta("3") == .tieni)
    }

    @Test func giorniConRicordi() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Rome")!
        let g = { (a: Int, m: Int, d: Int) in c.date(from: DateComponents(year: a, month: m, day: d, hour: 12))! }
        #expect(Raccolte.giorniPieni([Voce(id: "a", data: g(2024, 3, 5)), Voce(id: "b", data: g(2026, 7, 9)), Voce(id: "c")], oggi: g(2026, 12, 23), calendario: c) == [305])
    }
}

@Suite struct ProveInventario {
    @Test func nomiDaFuori() {
        for n in ["IMG_1234.HEIC", "IMG_E0042.JPG", "RPReplay_Final1700000000.MP4", "DSC01234.ARW", "20260812_101500.jpg", "Vacanze.jpg", "IMG_0001 2.jpeg"] { #expect(!Peso.daFuori(nome: n), "\(n)") }
        for n in ["IMG-20260812-WA0003.jpg", "3F2504E0-4F89-41D3-9A0C-0305E82C3301.jpg", "WhatsApp Image 2026.jpeg", "FB_IMG_16.jpg"] { #expect(Peso.daFuori(nome: n), "\(n)") }
    }

    /// Due foto simili di giorni diversi si vedono insieme, ma non si propone di eliminarle.
    @Test func proposteSoloDelloStessoMomento() {
        let v = ["m": Voce(id: "m", data: giorno(2026, 5, 1, 10)), "v": Voce(id: "v", data: giorno(2026, 5, 1, 10, 4)), "l": Voce(id: "l", data: giorno(2026, 5, 2, 10)), "p": Voce(id: "p", data: giorno(2026, 5, 1, 10, 1), tratti: .preferita), "s": Voce(id: "s")]
        #expect(Gruppo(voci: ["m", "v", "l", "p", "s"], migliore: "m").superflue { v[$0] } == ["v"])
        #expect(Gruppo(voci: ["m", "v", "l", "p", "s"], migliore: "m", stessaImmagine: true).superflue { v[$0] } == ["v", "l", "s"])
    }

    @Test func categorie() {
        let v = [Voce(id: "s1", tratti: .screenshot, byte: 10), Voce(id: "s2", tratti: .screenshot, byte: 10), Voce(id: "s3", tratti: [.screenshot, .preferita], byte: 10),
                 Voce(id: "g1", data: giorno(2026, 5, 1, 10, 0, 0), byte: 100), Voce(id: "g2", data: giorno(2026, 5, 1, 10, 0, 3), byte: 90), Voce(id: "g3", data: giorno(2026, 5, 1, 10, 0, 6), byte: 80), Voce(id: "v", tratti: .video, durata: 60, byte: 200_000_000), Voce(id: "vv", tratti: .video, durata: 2, byte: 2_000_000),
                 Voce(id: "b", byte: 7), Voce(id: "c1", byte: 50), Voce(id: "c2", byte: 50)]
        let a = ["b": analisi(1) { $0.nitidezza = 0.02; $0.estetica = -0.3 }]
        let simili = [Gruppo(voci: ["g1", "g2", "g3"], migliore: "g1")], copie = [Gruppo(voci: ["c1", "c2"], migliore: "c1", stessaImmagine: true)]
        var scelte: [String: Scelta] = ["s2": .tieni]
        func calcola() -> Inventario { Inventario(voci: v, analisi: a, simili: simili, copie: copie, proposte: [], scelta: { scelte[$0] ?? .nessuna }) }
        var i = calcola()
        #expect(i[.screenshot].voci == ["s1"]); #expect(i[.video].voci == ["v"]); #expect(i[.difettose].voci == ["b"])
        #expect(i.simili.count == 1); #expect(i[.simili].byte == 170); #expect(i[.copie].byte == 50); #expect(i.daRivedere == 10 + 7 + 170 + 50)
        // La migliore è stata segnata: il gruppo resta e ne sceglie un'altra.
        scelte["g1"] = .elimina; i = calcola()
        #expect(i.simili[0].voci == ["g2", "g3"]); #expect(i.simili[0].migliore != "g1")
        scelte["g2"] = .tieni; scelte["g3"] = .tieni; i = calcola()
        #expect(i.simili.isEmpty)
    }
}
