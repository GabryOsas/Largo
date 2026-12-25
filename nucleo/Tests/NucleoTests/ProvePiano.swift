import Foundation
import Testing
@testable import Nucleo

private func v(_ id: String, _ mb: Double, _ t: Voce.Tratti = [], data: Date = giorno(2026, 6, 1), durata: Double = 0) -> Voce { Voce(id: id, data: data, tratti: t, durata: durata, byte: Int64(mb * 1e6)) }

private func piano(_ voci: [Voce], copie: [Gruppo] = [], simili: [Gruppo] = [], analisi: [String: Analisi] = [:], scaduti: Set<String> = [], scelte: [String: Scelta] = [:]) -> Piano {
    let m = Dictionary(uniqueKeysWithValues: voci.map { ($0.id, $0) }), s: (String) -> Scelta = { scelte[$0] ?? .nessuna }
    return Piano(Inventario(voci: voci, analisi: analisi, simili: simili, copie: copie, proposte: [], scelta: s), voce: { m[$0] }, scelta: s, scaduto: scaduti.contains)
}

@Suite struct ProvePiano {
    @Test func primaCiòCheRendeDiPiù() {
        let voci = [v("piccolo", 2, .screenshot), v("enorme", 900, .video, durata: 60), v("medio", 80, .video, durata: 20), v("a", 5), v("b", 5)]
        let p = piano(voci, copie: [Gruppo(voci: ["a", "b"], migliore: "a", stessaImmagine: true)])
        #expect(p.passi.map(\.id) == ["enorme", "medio", "a", "piccolo"])
        #expect(p.passi[2].byte == 5_000_000)
    }

    @Test func nessunaFotoDueVolte() {
        var c = Caso(seme: 3)
        let voci = (0..<400).map { i in v("\(i)", Double.random(in: 1...90, using: &c), [[], .screenshot, .video, .ricevuta][i % 4], durata: 10) }
        let g = stride(from: 0, to: 60, by: 3).map { i in Gruppo(voci: ["\(i)", "\(i + 1)", "\(i + 2)"], migliore: "\(i)") }
        let p = piano(voci, copie: Array(g.prefix(8)), simili: g)
        let tutte = p.passi.flatMap(\.voci)
        #expect(Set(tutte).count == tutte.count); #expect(!p.passi.isEmpty)
    }

    @Test func protetteEDeciseRestanoFuori() {
        let p = piano([v("cuore", 500, [.video, .preferita], durata: 9), v("tenuta", 500, .video, durata: 9), v("dopo", 9, .screenshot), v("libera", 9, .screenshot)], scelte: ["tenuta": .tieni, "dopo": .dopo])
        #expect(p.passi.map(\.id) == ["libera"])
    }

    @Test func traguardiRaggiungibili() {
        let p = piano((0..<40).map { v("v\($0)", 300, .video, durata: 30) })
        #expect(p.massimo == 12_000_000_000); #expect(p.traguardi == [500_000_000, 1_000_000_000, 2_000_000_000])
        let uno = p.stima(1_000_000_000), due = p.stima(2_000_000_000)
        #expect(uno.scelte == 10); #expect(uno.secondi == 60); #expect(uno.minuti == 1); #expect(due.scelte > uno.scelte)
        #expect(piano([]).traguardi.isEmpty); #expect(piano([v("x", 10, .screenshot)]).traguardi.isEmpty)
    }

    /// Chi tiene sempre i video deve smettere di vederseli proporre.
    @Test func cambiaIdeaMentreDecidi() {
        let voci = (0..<10).map { v("v\($0)", 100, .video, durata: 30) } + (0..<30).map { v("s\($0)", 12, .screenshot) }
        var p = piano(voci), fila = p.ordina(p.passi, mancano: 400_000_000)
        #expect(fila[0].tipo == .video)
        var tenuti = 0
        while fila.first?.tipo == .video, tenuti < 10 { p.registra(fila[0], quota: 0); fila = p.ordina(Array(fila.dropFirst()), mancano: 400_000_000); tenuti += 1 }
        #expect(tenuti < 6, "continua a proporre video dopo \(tenuti) rifiuti"); #expect(fila[0].tipo == .screenshot)
    }

    @Test func leScelteSimiliStannoVicine() {
        var c = Caso(seme: 9)
        let voci = (0..<20).map { v("v\($0)", Double.random(in: 41...60, using: &c), .video, durata: 9) } + (0..<20).map { v("s\($0)", Double.random(in: 5...12, using: &c), .screenshot) }
        let p = piano(voci), n = p.stima(250_000_000).scelte, fila = p.ordina(p.passi, mancano: 250_000_000).prefix(n)
        let cambi = zip(fila, fila.dropFirst()).filter { $0.tipo != $1.tipo }.count
        #expect(cambi <= 1)
    }
}

@Suite struct ProveAppunti {
    private let scatto = giorno(2026, 11, 20)
    private func capisci(_ t: String) -> Appunto { Appunto.capisci(t, scattata: scatto, calendario: roma) }

    @Test func tipi() {
        let casi: [(String, Appunto.Tipo)] = [
            ("Messaggi\nIl tuo codice di verifica è 482913. Non condividerlo con nessuno.\nScade tra 10 minuti.", .codice),
            ("Your verification code is 493 201", .codice),
            ("Biglietto\nMilano Centrale - Roma Termini\nPartenza 22 novembre 2026, ore 08:10\nTreno 9623, carrozza 5, posto 12A\nCodice prenotazione K7TQ2M", .biglietto),
            ("Spedizione\nIn consegna\nIl tuo pacco arriverà oggi entro le 18:00\nNumero di tracciamento 1Z999AA10123", .spedizione),
            ("Solo per te\nSconto del 20%\nValido fino al 30 novembre 2026\nUsa il codice AUTUNNO20 alla cassa", .offerta),
            ("Marta\nCi vediamo alle otto davanti al cinema?\nVa bene, porto io i biglietti\nPerfetto, a dopo", .altro),
            ("Bonifico eseguito\nImporto 250,00 €\nIBAN IT60 X054 2811", .pagamento),
            ("Riepilogo ordine\nSpedizione 4,90 €\nTotale 38,80 €\nPagamento con carta", .pagamento),
            ("Rete Wi-Fi ospiti\nPassword: girasole88", .accesso),
            ("Codici di recupero\nConserva questi codici: 48291033 11029384", .accesso),
            ("Avvia\n24 min (18 km)\nPercorso più veloce, traffico regolare\nIn auto", .percorso),
            ("1.204 mi piace\nVisualizza tutti e 38 i commenti", .social),
            ("Giulia\nonline\nciao 10:02\narrivo 10:05\nok 10:06\nperfetto 10:09", .conversazione),
            ("Tiramisù\n500 g di mascarpone\n6 uova fresche", .altro), ("", .altro)]
        for (t, atteso) in casi { #expect(capisci(t).tipo == atteso, "\(t.prefix(40))") }
    }

    @Test func scadenze() {
        let treno = capisci("Treno 9623 posto 12A partenza 22 novembre 2026")
        #expect(!treno.scaduto(giorno(2026, 11, 22, 20))); #expect(treno.scaduto(giorno(2026, 11, 23, 1)))
        let codice = capisci("Il tuo codice è 482913"); #expect(!codice.scaduto(giorno(2026, 11, 20, 18))); #expect(codice.scaduto(giorno(2026, 11, 22)))
        // Senza una data scritta un buono può valere ancora.
        #expect(capisci("Coupon sconto 10%").scadenza == nil)
        for t in ["Bonifico importo 20,00 € IBAN IT60 del 1/1/2026", "Password 12345678 il tuo codice", "Tiramisù 12/03/2020"] { #expect(capisci(t).scadenza == nil, "\(t)") }
        // Una data di nascita sul biglietto non lo fa scadere prima.
        #expect(capisci("Volo AZ 610 passeggero nato il 3 maggio 1990 partenza 14/12/2026").scadenza == roma.startOfDay(for: giorno(2026, 12, 15)))
        #expect(capisci("Volo gate B2 nato il 3 maggio 1990").scadenza == nil)
    }

    @Test func date() {
        func d(_ t: String) -> [Date] { Datario.trova(t, riferimento: scatto, calendario: roma) }
        #expect(d("sabato 22 novembre 2026 ore 21") == [giorno(2026, 11, 22)]); #expect(d("22/11/2026") == [giorno(2026, 11, 22)]); #expect(d("22.11.26") == [giorno(2026, 11, 22)])
        #expect(d("2026-11-22") == [giorno(2026, 11, 22)]); #expect(d("Nov 22, 2026") == [giorno(2026, 11, 22)]); #expect(d("ven 8 gen") == [giorno(2027, 1, 8)]); #expect(d("3 dic") == [giorno(2026, 12, 3)])
        for t in ["31 aprile 2026", "45/13/2026", "+39 333 12 34 567", "192.168.1.26", "ore 18.30", "12 marce", "versione 2.4"] { #expect(d(t).isEmpty, "\(t) -> \(d(t))") }
    }

    @Test func suDisco() throws {
        let u = fileTemporaneo(), a = ArchivioAnalisi(url: u), k = Contenuto(letto: true, appunto: Appunto(.codice, scadenza: giorno(2026, 12, 1)))
        a.salva(contenuti: [("x", k), ("y", Contenuto()), ("z", Contenuto(letto: true))]); a.dimentica(["z"])
        let b = ArchivioAnalisi(url: u)
        #expect(b.contenuti["x"] == k); #expect(b.contenuti["y"] == Contenuto()); #expect(b.contenuti["z"] == nil)
    }
}
