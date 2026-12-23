import Foundation

public struct Gruppo: Identifiable, Hashable, Sendable {
    public var id: String { voci.first ?? "" }
    /// In ordine di data.
    public var voci: [String]
    public var migliore: String
    public var motivi: [Motivo]
    /// Vero quando sono la stessa immagine salvata più volte, non scatti diversi.
    public var stessaImmagine: Bool

    public init(voci: [String], migliore: String, motivi: [Motivo] = [], stessaImmagine: Bool = false) {
        self.voci = voci; self.migliore = migliore; self.motivi = motivi; self.stessaImmagine = stessaImmagine
    }
}

extension Gruppo {
    /// Le foto che si può proporre di eliminare: copie della stessa immagine, o scatti dello stesso momento della migliore.
    /// Due foto simili di giorni diversi si mostrano insieme, ma la scelta resta a chi guarda.
    public func superflue(_ voce: (String) -> Voce?) -> [String] {
        let quando = voce(migliore)?.data
        return voci.filter { id in
            guard id != migliore, let v = voce(id), !v.protetta else { return false }
            if stessaImmagine { return true }
            guard let quando, let d = v.data else { return false }
            return abs(d.timeIntervalSince(quando)) <= 600
        }
    }
}

extension Gruppo {
    /// I gruppi di cui non resterebbe nessuna foto eliminando `ids`. Le foto già sparite non contano.
    /// Una coppia identica dentro una serie più grande si giudica con la serie: se lì qualcosa resta, non si perde niente.
    public static func senzaSuperstiti(_ ids: Set<String>, _ gruppi: [Gruppo], esiste: (String) -> Bool) -> [Gruppo] {
        guard !ids.isEmpty else { return [] }
        var viste = Set<String>(), persi: [Gruppo] = []
        for g in gruppi.sorted(by: { ($0.voci.count, $0.id) > ($1.voci.count, $1.id) }) {
            let v = g.voci.filter(esiste)
            guard v.count > 1, viste.isDisjoint(with: v) else { continue }
            viste.formUnion(v)
            if v.allSatisfy(ids.contains) { persi.append(Gruppo(voci: v, migliore: v.contains(g.migliore) ? g.migliore : v[0], motivi: g.motivi, stessaImmagine: g.stessaImmagine)) }
        }
        return persi
    }
}

public enum Motivo: String, Sendable, Hashable {
    case preferita = "È tra le preferite"
    case modificata = "L'hai modificata"
    case occhiAperti = "Occhi aperti"
    case voltiMigliori = "Volti più riusciti"
    case nitida = "Più nitida"
    case luce = "Luce migliore"
    case bella = "Composizione migliore"
    case risoluzione = "Qualità più alta"
}

public enum Severita: Int, Sendable, CaseIterable {
    case prudente = 0, equilibrata = 1, ampia = 2
    var scarto: Float { switch self { case .prudente: 0.03; case .equilibrata: 0; case .ampia: -0.04 } }
}

public enum Simili {
    /// Quanto devono somigliarsi due foto per essere lo stesso momento. Più tempo passa fra gli scatti,
    /// più devono essere uguali: la soglia sale con il logaritmo dei secondi.
    static func soglia(secondi: Double, servizio: Bool, severita: Severita) -> Float {
        // Appunti e schermate si somigliano tutti: due pagine diverse non sono copie.
        if servizio { return 0.985 }
        let punti: [(Double, Float)] = [(2, 0.78), (15, 0.83), (60, 0.87), (600, 0.92), (86_400, 0.955), (31_536_000, 0.965)]
        let t = max(0, secondi)
        var s = punti.last!.1
        if t <= punti[0].0 { s = punti[0].1 } else {
            for i in 1..<punti.count where t <= punti[i].0 {
                let (a, b) = (punti[i - 1], punti[i])
                let k = Float((log(t) - log(a.0)) / (log(b.0) - log(a.0)))
                s = a.1 + (b.1 - a.1) * k
                break
            }
        }
        return min(0.98, s + severita.scarto)
    }

    /// Impronte di foto prese a caso non devono somigliarsi. Se succede, Vision su questo telefono non sta distinguendo niente
    /// e qualunque gruppo sarebbe inventato: meglio non proporne nessuno. Misurato su foto vere: mediana 0,42.
    static func affidabili(_ v: [(impronta: Impronta, firma: UInt64, tempo: Double)]) -> Bool {
        guard v.count >= 12 else { return true }
        var caso = Caso(seme: 11), s: [Float] = []
        for _ in 0..<3_000 where s.count < 600 {
            let a = Int.random(in: 0..<v.count, using: &caso), b = Int.random(in: 0..<v.count, using: &caso)
            // Solo coppie che anche i pixel danno per diverse, scattate in momenti lontani.
            guard a != b, abs(v[a].tempo - v[b].tempo) > 3_600, (v[a].firma ^ v[b].firma).nonzeroBitCount >= 20 else { continue }
            s.append(v[a].impronta.somiglianza(v[b].impronta))
        }
        guard s.count >= 30 else { return true }
        return s.sorted()[s.count / 2] < 0.8
    }

    struct Arco { var a: Int32, b: Int32, margine: Float }

    /// Trova i gruppi in tutta la libreria. Ogni coppia viene confrontata davvero, senza scorciatoie:
    /// con impronte da 256 byte ventimila foto richiedono pochi secondi.
    public static func gruppi(_ voci: [Voce], _ analisi: [String: Analisi], severita: Severita = .equilibrata,
                              annullato: @Sendable () -> Bool = { false }) -> [Gruppo] {
        struct Nodo { var voce: Voce; var a: Analisi; var t: Double; var servizio: Bool }
        let nodi: [Nodo] = voci.compactMap { v in
            guard !v.video, let a = analisi[v.id], a.impronta != nil else { return nil }
            let schermo = !v.tratti.isDisjoint(with: [.screenshot, .registrazioneSchermo])
            return Nodo(voce: v, a: a, t: v.data?.timeIntervalSince1970 ?? 0, servizio: schermo || a.servizio)
        }.sorted { ($0.t, $0.voce.id) < ($1.t, $1.voce.id) }
        let n = nodi.count
        guard n > 1, affidabili(nodi.filter { !$0.servizio }.map { ($0.a.impronta!, $0.a.firma, $0.t) }) else { return [] }

        let lati = Impronta.lati
        var tavola = [Int8](); tavola.reserveCapacity(n * lati)
        for x in nodi { tavola.append(contentsOf: x.a.impronta!.v) }
        let inverse: [Float] = nodi.map { 1 / max(1, Float(Impronta.prodotto($0.a.impronta!.v, $0.a.impronta!.v)).squareRoot()) }
        let tempi = nodi.map(\.t), servizi = nodi.map(\.servizio), firme = nodi.map(\.a.firma)
        let raffiche = nodi.map(\.voce.raffica)
        // Sotto questo valore nessuna soglia può essere superata: si scarta con un solo confronto.
        let minima = soglia(secondi: 0, servizio: false, severita: severita)

        let pezzi = max(1, min(64, n / 64))
        let blocco = NSLock()
        nonisolated(unsafe) var archi: [Arco] = []
        DispatchQueue.concurrentPerform(iterations: pezzi) { pezzo in
            var miei: [Arco] = []
            tavola.withUnsafeBufferPointer { t in
                // Righe distribuite a pettine, perché le prime hanno più confronti delle ultime.
                var i = pezzo
                while i < n {
                    if annullato() { return }
                    let pi = t.baseAddress! + i * lati
                    for j in (i + 1)..<max(i + 1, n) {
                        var s = Float(Impronta.prodotto(pi, t.baseAddress! + j * lati)) * inverse[i] * inverse[j]
                        if let r = raffiche[i], r == raffiche[j] { s = max(s, 0.995) }
                        guard s >= minima else { continue }
                        let servizio = servizi[i] || servizi[j]
                        var limite = soglia(secondi: tempi[j] - tempi[i], servizio: servizio, severita: severita)
                        let distanza = (firme[i] ^ firme[j]).nonzeroBitCount
                        // Due pagine di appunti sono la stessa solo se combaciano anche nella disposizione.
                        if servizio, distanza > 3 { continue }
                        // A più di dieci minuti di distanza la sola impronta non basta: deve combaciare anche la disposizione.
                        if tempi[j] - tempi[i] > 600, distanza > 20 { continue }
                        // La disposizione uguale è una prova in più, quella opposta un sospetto.
                        if distanza <= 6 { limite -= 0.02 } else if distanza >= 28 { limite += 0.02 }
                        if s >= limite { miei.append(Arco(a: Int32(i), b: Int32(j), margine: s - limite)) }
                    }
                    i += pezzi
                }
            }
            blocco.lock(); archi.append(contentsOf: miei); blocco.unlock()
        }
        if annullato() { return [] }

        // Si uniscono prima le coppie più sicure. Due gruppi si fondono solo se quasi tutte le loro foto si somigliano:
        // così A simile a B e B simile a C non trascina insieme A e C.
        archi.sort { ($0.margine, $1.a, $1.b) > ($1.margine, $0.a, $0.b) }
        var vicini = Set<UInt64>(minimumCapacity: archi.count)
        for e in archi { vicini.insert(UInt64(UInt32(e.a)) << 32 | UInt64(UInt32(e.b))) }
        func simili(_ x: Int, _ y: Int) -> Bool { vicini.contains(UInt64(min(x, y)) << 32 | UInt64(max(x, y))) }
        var casa = Array(0..<n)
        var membri: [Int: [Int]] = [:]
        for e in archi {
            let ca = casa[Int(e.a)], cb = casa[Int(e.b)]
            if ca == cb { continue }
            let ma = membri[ca] ?? [ca], mb = membri[cb] ?? [cb]
            var si = 0
            for x in ma { for y in mb where simili(x, y) { si += 1 } }
            guard Double(si) >= 0.75 * Double(ma.count * mb.count) else { continue }
            let (grande, piccolo, mg, mp) = ma.count >= mb.count ? (ca, cb, ma, mb) : (cb, ca, mb, ma)
            for x in mp { casa[x] = grande }
            membri[grande] = mg + mp
            membri[piccolo] = nil
        }
        let quando = Dictionary(uniqueKeysWithValues: nodi.map { ($0.voce.id, $0.t) })
        return membri.values.filter { $0.count > 1 }.map { m -> Gruppo in
            let ordinati = m.sorted()
            let g = ordinati.map { (nodi[$0].voce, nodi[$0].a) }
            let (migliore, motivi) = Migliore.scegli(g)
            let stessa = ordinati.dropFirst().allSatisfy {
                (firme[$0] ^ firme[ordinati[0]]).nonzeroBitCount <= 4 && nodi[$0].a.impronta!.somiglianza(nodi[ordinati[0]].a.impronta!) > 0.97
                    && abs(tempi[$0] - tempi[ordinati[0]]) > 5
            }
            return Gruppo(voci: g.map(\.0.id), migliore: migliore, motivi: motivi, stessaImmagine: stessa)
        }.sorted { a, b in (quando[a.voci.last!] ?? 0, a.id) > (quando[b.voci.last!] ?? 0, b.id) }
    }
}

extension Simili {
    /// Controllo finale sui pixel veri. Le pagine e le schermate restano insieme solo se sono la stessa immagine;
    /// alle foto si toglie la dicitura "stessa foto" quando non è vera. `griglia` restituisce nil se l'immagine non è disponibile.
    public static func verifica(_ gruppi: [Gruppo], pagina: (String) -> Bool, schermata: (String) -> Bool, griglia: (String) async -> Griglia?) async -> [Gruppo] {
        var esito: [Gruppo] = []
        for g in gruppi {
            let pagine = g.voci.contains(where: pagina)
            guard pagine || g.stessaImmagine else { esito.append(g); continue }
            guard let base = await griglia(g.migliore) else { if !pagine { var x = g; x.stessaImmagine = false; esito.append(x) }; continue }
            var uguali: [String] = []
            for v in g.voci {
                if v == g.migliore { uguali.append(v); continue }
                if let x = await griglia(v), base.stessa(x, schermata: schermata(v) && schermata(g.migliore)) { uguali.append(v) }
            }
            if uguali.count == g.voci.count { var x = g; x.stessaImmagine = true; esito.append(x) }
            else if pagine { if uguali.count > 1 { esito.append(Gruppo(voci: uguali, migliore: g.migliore, motivi: g.motivi, stessaImmagine: true)) } }
            else { var x = g; x.stessaImmagine = false; esito.append(x) }
        }
        return esito
    }
}

public enum Migliore {
    /// Sceglie la foto da tenere e spiega perché. I voti sono relativi al gruppo: conta chi è meglio qui.
    public static func scegli(_ g: [(Voce, Analisi)]) -> (String, [Motivo]) {
        guard let primo = g.first else { return ("", []) }
        guard g.count > 1 else { return (primo.0.id, []) }
        func relativo(_ f: (Voce, Analisi) -> Float) -> [Float] {
            let v = g.map { f($0.0, $0.1) }
            let (lo, hi) = (v.min()!, v.max()!)
            return hi - lo < 1e-4 ? v.map { _ in 0.5 } : v.map { ($0 - lo) / (hi - lo) }
        }
        // Se tutto il gruppo è stato riguardato da vicino, conta la nitidezza del soggetto e non della foto intera.
        let vicino = g.allSatisfy { $0.1.raffinata }
        func fuoco(_ a: Analisi) -> Float { vicino ? a.nitidezzaSoggetto : a.nitidezza }
        let conVolti = g.filter { $0.1.volti > 0 }.count * 2 > g.count
        let nitide = relativo { fuoco($1) }
        let belle = relativo { $1.estetica }
        let grandi = relativo { v, _ in Float(v.pixel) }
        let luci = relativo { _, a in 1 - abs(a.luce - 0.48) - a.bianchi - a.neri * 0.5 }
        let volti = relativo { $1.qualitaVolti }
        // Differenze minuscole non devono decidere: ogni voto pesa quanto è ampio lo scarto reale nel gruppo.
        func ampiezza(_ f: (Voce, Analisi) -> Float, piena: Float) -> Float {
            let v = g.map { f($0.0, $0.1) }
            return min(1, (v.max()! - v.min()!) / piena)
        }
        let kN = ampiezza({ fuoco($1) }, piena: 0.25), kB = ampiezza({ $1.estetica }, piena: 0.3)
        let kV = ampiezza({ $1.qualitaVolti }, piena: 0.2), kL = ampiezza({ _, a in a.luce }, piena: 0.2)
        let latoMassimo = Float(g.map(\.0.pixel).max()!)

        var voti: [Float] = []
        for (i, (v, a)) in g.enumerated() {
            var s: Float = 0
            if v.preferita { s += 6 }
            if v.tratti.contains(.modificata) { s += 4 }
            // La copia inviata in chat è più piccola: vince sempre l'originale.
            if Float(v.pixel) < latoMassimo * 0.7 { s -= 3 }
            if v.tratti.contains(.ricevuta) { s -= 0.4 }
            s += 0.3 * grandi[i]
            if conVolti {
                s += a.volti == 0 ? -1 : 0
                s += 2.4 * min(a.occhi, 0.6) / 0.6
                s += 1.3 * volti[i] * kV
            }
            s += (conVolti ? 0.8 : 1.4) * nitide[i] * kN
            s += (conVolti ? 0.7 : 1.2) * belle[i] * kB
            s += 0.4 * luci[i] * kL
            if a.difetto != nil { s -= 2 }
            voti.append(s)
        }
        let k = voti.indices.max { (voti[$0], $0) < (voti[$1], $1) }!
        let (v, a) = g[k]
        let altri = g.indices.filter { $0 != k }.map { g[$0] }
        func media(_ f: (Voce, Analisi) -> Float) -> Float { altri.reduce(0) { $0 + f($1.0, $1.1) } / Float(altri.count) }
        var motivi: [Motivo] = []
        if v.preferita { motivi.append(.preferita) }
        if v.tratti.contains(.modificata) { motivi.append(.modificata) }
        if conVolti, a.occhi >= 0.5, altri.contains(where: { $0.1.volti > 0 && $0.1.occhi < 0.35 }) { motivi.append(.occhiAperti) }
        if conVolti, a.qualitaVolti > media({ $1.qualitaVolti }) + 0.06 { motivi.append(.voltiMigliori) }
        if fuoco(a) > media({ fuoco($1) }) + 0.06 { motivi.append(.nitida) }
        if Float(v.pixel) > media({ v, _ in Float(v.pixel) }) * 1.3 { motivi.append(.risoluzione) }
        if a.estetica > media({ $1.estetica }) + 0.08 { motivi.append(.bella) }
        if abs(a.luce - 0.48) + 0.08 < media({ abs($1.luce - 0.48) }) { motivi.append(.luce) }
        return (v.id, Array(motivi.prefix(2)))
    }
}
