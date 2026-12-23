import Foundation
import Testing
@testable import Nucleo

@Suite struct ProveRicerca {
    private let oggi = giorno(2026, 12, 23)
    private func d(_ t: String) -> Domanda { Domanda.capisci(t, oggi: oggi, calendario: roma) }

    @Test func capisceLeDomande() {
        #expect(d("foto del mare").parole == ["mare"]); #expect(d("Tramonti al mare").parole == ["tramonti", "mare"]); #expect(d("le foto della torta di compleanno").parole == ["torta di compleanno"])
        let e = d("il cibo dell'estate 2025"); #expect(e.parole == ["cibo"]); #expect(e.anni == [2025]); #expect(e.mesi == [6, 7, 8, 9])
        #expect(d("screenshot di ieri").tipi == [.screenshot]); #expect(d("screenshot di ieri").periodo == giorno(2026, 12, 22, 0)..<giorno(2026, 12, 23, 0)); #expect(d("screenshot di ieri").parole.isEmpty)
        #expect(d("video più di 100 MB").minimo == 100_000_000); #expect(d("video più di 100 MB").tipi == [.video]); #expect(d("oltre 1,5 giga").minimo == 1_500_000_000); #expect(d("video pesanti").pesanti)
        #expect(d("agosto dell'anno scorso").mesi == [8]); #expect(d("agosto dell'anno scorso").anni == [2025]); #expect(d("mese scorso").periodo == giorno(2026, 11, 1, 0)..<giorno(2026, 12, 1, 0))
        #expect(d("quest'estate").anni == [2026]); #expect(d("Roma 2024").parole == ["roma"]); #expect(d("Roma 2024").anni == [2024]); #expect(d("foto con il cane").parole == ["cane"])
        #expect(d("").vuota); #expect(d("le foto").vuota); #expect(d("  di del ").vuota)
    }

    @Test func leParoleTrovanoGliArgomenti() {
        for (p, t) in [("mare", "ocean"), ("mare", "beach"), ("tramonti", "sunset_sunrise"), ("torte", "cake"), ("cani", "dog"), ("gatto", "kitten"), ("macchina", "automobile"), ("fiori", "flower"), ("caffè", "coffee"), ("scontrini", "receipt"), ("laghi", "lake"), ("barche", "boat"), ("natale", "christmas_tree"), ("bosco", "forest"), ("boschi", "forest"), ("matrimonio", "wedding")] {
            #expect(Vocabolario.temi(per: p).contains(t), "\(p) non porta a \(t): \(Vocabolario.temi(per: p))")
        }
        for p in ["roma", "zxcv", "firenze", "marco"] { #expect(Vocabolario.temi(per: p).isEmpty, "\(p) -> \(Vocabolario.temi(per: p))") }
        #expect(Vocabolario.conosciuti > 750)
        // Ogni argomento da sfogliare deve usare nomi che Vision conosce davvero.
        for a in Vocabolario.argomenti { for t in a.temi where t != "party" { #expect(Vocabolario.nome(t) != nil, "\(a.nome): \(t)") } }
    }

    @Test func trova() {
        func v(_ id: String, _ g: Date, _ t: Voce.Tratti = [], mb: Double = 3) -> Voce { Voce(id: id, data: g, tratti: t, durata: t.contains(.video) ? 10 : 0, byte: Int64(mb * 1e6)) }
        let voci = [v("spiaggia", giorno(2026, 8, 3)), v("oceano", giorno(2025, 8, 3)), v("bosco", giorno(2026, 8, 4)), v("treno", giorno(2026, 11, 2), .screenshot), v("film", giorno(2026, 5, 1), .video, mb: 300), v("corto", giorno(2026, 5, 2), .video, mb: 20)]
        let k: [String: Contenuto] = ["spiaggia": Contenuto(temi: ["beach": 80, "sky": 90]), "oceano": Contenuto(temi: ["ocean": 77]), "bosco": Contenuto(temi: ["forest": 90, "ocean": 12]),
                                       "treno": Contenuto(testo: Testo.liscio("Milano Centrale - Roma Termini\nTreno 9623"), letto: true), "film": Contenuto(temi: ["beach": 60])]
        func t(_ q: String, _ vicine: [String: @Sendable (Voce) -> Bool] = [:]) -> [String] { Ricerca.trova(d(q), voci, analisi: [:], contenuti: k, calendario: roma, vicine: vicine) }
        #expect(t("mare") == ["spiaggia", "oceano", "film"]); #expect(t("mare 2025") == ["oceano"]); #expect(t("video al mare") == ["film"]); #expect(t("mare in agosto") == ["spiaggia", "oceano"])
        #expect(t("treno roma") == ["treno"]); #expect(t("9623") == ["treno"]); #expect(t("video più di 100 mb") == ["film"]); #expect(t("video pesanti") == ["film", "corto"]); #expect(t("mare cielo") == ["spiaggia"])
        #expect(t("niente di simile").isEmpty); #expect(t("bar").isEmpty)
        #expect(t("foto a roma", ["roma": { $0.id == "bosco" }]) == ["treno", "bosco"])
        #expect(Ricerca.sconosciute(d("mare a Rimini")) == ["rimini"])
    }

    @Test func contenutoSuDisco() throws {
        let u = fileTemporaneo(), a = ArchivioAnalisi(url: u)
        let k = Contenuto(temi: ["beach": 80, "sky": 91], testo: "però è così\nseconda riga", letto: true, appunto: Appunto(.codice, scadenza: giorno(2026, 12, 1)))
        a.salva(contenuti: [("x", k), ("y", Contenuto()), ("z", Contenuto(letto: true))]); a.dimentica(["z"])
        let b = ArchivioAnalisi(url: u)
        #expect(b.contenuti["x"] == k); #expect(b.contenuti["y"] == Contenuto()); #expect(b.contenuti["z"] == nil)
    }

    @Test func veloceSuLibrerieGrandi() {
        var c = Caso(seme: 4)
        let nomi = ["beach", "sky", "dog", "food", "tree", "car"]
        let voci = (0..<30_000).map { Voce(id: "\($0)", data: giorno(2020, 1, 1).addingTimeInterval(Double($0) * 7_000), byte: 3_000_000) }
        let k = Dictionary(uniqueKeysWithValues: voci.map { ($0.id, Contenuto(temi: [nomi[Int.random(in: 0..<6, using: &c)]: 80], testo: Int($0.id)! % 9 == 0 ? String(repeating: "testo di prova con molte parole ", count: 12) : "", letto: true)) })
        let t = Date(), r = Ricerca.trova(d("mare 2023"), voci, analisi: [:], contenuti: k, calendario: roma)
        #expect(!r.isEmpty); #expect(Date().timeIntervalSince(t) < 2.5, "ricerca lenta: \(Date().timeIntervalSince(t)) s")
    }
}
