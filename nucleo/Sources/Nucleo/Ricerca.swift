import Foundation

/// Quello che c'è in una foto: gli argomenti riconosciuti e il testo che si legge.
public struct Contenuto: Sendable, Equatable {
    /// Argomenti di Vision con la sicurezza da 0 a 100.
    public var temi: [String: UInt8]
    public var testo: String
    /// Vero se il testo è stato cercato, anche quando non ce n'è.
    public var letto: Bool
    public var appunto: Appunto?
    public init(temi: [String: UInt8] = [:], testo: String = "", letto: Bool = false, appunto: Appunto? = nil) { self.temi = temi; self.testo = testo; self.letto = letto; self.appunto = appunto }

    static let versione: UInt8 = 1

    func scrivi(_ s: inout Scrittore) {
        s.intero(Self.versione)
        s.testo(temi.map { "\($0.key):\($0.value)" }.joined(separator: " "))
        s.testo(testo); s.intero(UInt8(letto ? 1 : 0))
        s.intero(appunto.map { $0.tipo.rawValue + 1 } ?? 0); s.reale(appunto?.scadenza?.timeIntervalSince1970 ?? 0)
    }

    init?(_ l: inout Lettore) {
        guard l.intero(UInt8.self) == Self.versione, let t = l.testo(), let x = l.testo(), let k = l.intero(UInt8.self), let a = l.intero(UInt8.self), let d = l.double() else { return nil }
        temi = Dictionary(t.split(separator: " ").compactMap { p -> (String, UInt8)? in let q = p.split(separator: ":"); return q.count == 2 ? UInt8(q[1]).map { (String(q[0]), $0) } : nil }, uniquingKeysWith: { a, _ in a })
        testo = x; letto = k != 0
        appunto = a == 0 ? nil : Appunto.Tipo(rawValue: a - 1).map { Appunto($0, scadenza: d == 0 ? nil : Date(timeIntervalSince1970: d)) }
    }
}

/// Una ricerca scritta con parole proprie, divisa in quello che chiede: che cosa, quando, che tipo e quanto grande.
public struct Domanda: Sendable, Equatable {
    public enum Tipo: String, Sendable, CaseIterable {
        case video = "Video", foto = "Foto", screenshot = "Screenshot", registrazione = "Registrazioni schermo", selfie = "Selfie", live = "Live Photo", panorama = "Panoramiche", ritratto = "Ritratti", preferita = "Preferite", ricevuta = "Da chat e web", difettosa = "Venute male", persone = "Persone"
    }
    /// Parole o locuzioni da trovare fra argomenti e testo.
    public var parole: [String] = []
    public var tipi: Set<Tipo> = []
    public var anni: Set<Int> = []
    public var mesi: Set<Int> = []
    public var periodo: Range<Date>?
    public var minimo: Int64?
    public var pesanti = false
    public var vuota: Bool { parole.isEmpty && tipi.isEmpty && anni.isEmpty && mesi.isEmpty && periodo == nil && minimo == nil && !pesanti }

    private static let inutili: Set<String> = Set("""
    a ad al allo alla ai agli alle all con col coi da dal dallo dalla dai dagli dalle dall di del dello della dei degli delle dell d e ed il lo la i gli le l in nel nello nella nei negli nelle nell su sul sullo sulla sui sugli sulle per tra fra un uno una
    che chi cui dove quando quelle quelli quella quello questa questo queste questi quest mie miei mia mio tutte tutti tutta tutto foto fotografia fotografie immagine immagini scatti scattate scattata fatte fatta fatti fatto trova trovami cerca cercami mostra mostrami fammi vedere voglio
    io ho ha abbiamo sono era erano c ci si anno mese giorno piu molto grandi grande pesanti pesante the of my photos with
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    private static let tipiPerFrase: [(String, Tipo)] = [
        ("registrazioni schermo", .registrazione), ("registrazione schermo", .registrazione), ("registrazioni dello schermo", .registrazione), ("live photo", .live), ("live", .live), ("video", .video), ("filmati", .video), ("filmato", .video), ("filmini", .video),
        ("screenshot", .screenshot), ("screen", .screenshot), ("schermate", .screenshot), ("schermata", .screenshot), ("selfie", .selfie), ("autoscatti", .selfie), ("panoramiche", .panorama), ("panoramica", .panorama),
        ("ritratti", .ritratto), ("ritratto", .ritratto), ("preferite", .preferita), ("preferiti", .preferita), ("preferita", .preferita), ("whatsapp", .ricevuta), ("telegram", .ricevuta), ("dalle chat", .ricevuta),
        ("sfocate", .difettosa), ("sfocata", .difettosa), ("mosse", .difettosa), ("venute male", .difettosa), ("buie", .difettosa), ("persone", .persone), ("persona", .persone), ("gente", .persone), ("volti", .persone), ("facce", .persone)]

    private static let stagioni: [String: Set<Int>] = ["estate": [6, 7, 8, 9], "inverno": [12, 1, 2], "primavera": [3, 4, 5], "autunno": [9, 10, 11]]

    public static func capisci(_ scritta: String, oggi: Date, calendario c: Calendar) -> Domanda {
        var d = Domanda(), t = " " + Testo.liscio(scritta) + " "
        /// Toglie dal testo quello che è già stato capito, così non finisce fra le parole da cercare.
        func toglie(_ modello: String) -> [String]? {
            guard let m = t.matches(modello).first, let r = t.range(of: m[0]) else { return nil }
            t.replaceSubrange(r, with: " "); return m
        }
        let anno = c.component(.year, from: oggi), mese = c.component(.month, from: oggi), inizio = c.startOfDay(for: oggi)
        func giorni(_ da: Int, _ a: Int) -> Range<Date> { c.date(byAdding: .day, value: da, to: inizio)!..<c.date(byAdding: .day, value: a, to: inizio)! }
        func interoMese(_ scarto: Int) -> Range<Date> {
            let primo = c.date(byAdding: .month, value: scarto, to: c.date(from: DateComponents(year: anno, month: mese, day: 1))!)!
            return primo..<c.date(byAdding: .month, value: 1, to: primo)!
        }
        // Quanto è grande: "più di 100 MB", "oltre 1 giga".
        if let m = toglie(#"(?:piu (?:grandi |pesanti )?di|oltre|sopra (?:i |gli )?|almeno|da)\s*(\d+(?:[.,]\d+)?)\s*(gb|giga|mb|mega)\b"#), let n = Double(m[1].replacingOccurrences(of: ",", with: ".")) {
            d.minimo = Int64(n * (m[2].lowercased().hasPrefix("g") ? 1e9 : 1e6))
        }
        // Quando.
        if toglie(#"\boggi\b"#) != nil { d.periodo = giorni(0, 1) }
        else if toglie(#"\bl'altro ieri\b"#) != nil { d.periodo = giorni(-2, -1) }
        else if toglie(#"\bieri\b"#) != nil { d.periodo = giorni(-1, 0) }
        else if let m = toglie(#"\bultim[iae] (\d{1,3}) (giorni|settimane|mesi)\b"#), let n = Int(m[1]) { d.periodo = giorni(-n * (m[2] == "giorni" ? 1 : m[2] == "settimane" ? 7 : 30), 1) }
        else if toglie(#"\b(?:settimana scorsa|scorsa settimana|ultima settimana)\b"#) != nil { d.periodo = giorni(-7, 1) }
        else if toglie(#"\b(?:questa settimana)\b"#) != nil { d.periodo = giorni(-6, 1) }
        else if toglie(#"\b(?:mese scorso|scorso mese)\b"#) != nil { d.periodo = interoMese(-1) }
        else if toglie(#"\b(?:questo mese)\b"#) != nil { d.periodo = interoMese(0) }
        if toglie(#"\b(?:anno scorso|scorso anno)\b"#) != nil { d.anni = [anno - 1] }
        if toglie(#"\bquest'?\s?anno\b"#) != nil { d.anni = [anno] }
        while let m = toglie(#"\b((?:19|20)\d{2})\b"#), let a = Int(m[1]) { d.anni.insert(a) }
        var stagione = false
        for (nome, m) in stagioni {
            if toglie("\\b(?:scors[oa] \(nome)|\(nome) scors[oa])\\b") != nil { d.mesi = m; stagione = true; if d.anni.isEmpty { d.anni = [mese > m.max()! || nome == "inverno" ? (nome == "inverno" ? anno : anno) : anno - 1] } }
            else if toglie("\\bquest'?[oa]? ?\(nome)\\b") != nil { d.mesi = m; stagione = true; if d.anni.isEmpty { d.anni = [mese < (m.min() ?? 1) ? anno - 1 : anno] } }
            else if toglie("\\b\(nome)\\b") != nil { d.mesi = m; stagione = true }
        }
        if !stagione { for m in 1...12 { if toglie("\\b\(Testo.liscio(Formati.mese(m)))\\b") != nil { d.mesi.insert(m) } } }
        // Che tipo di elemento.
        for (frase, tipo) in tipiPerFrase where toglie("\\b\(frase)\\b") != nil { d.tipi.insert(tipo) }
        if toglie(#"\b(?:pesant[ei]|piu grandi|ingombranti|enormi)\b"#) != nil { d.pesanti = true }
        // Tutto il resto è l'argomento: prima le locuzioni, poi le parole che restano.
        for l in Vocabolario.locuzioni where t.contains(" \(l) ") { t = t.replacingOccurrences(of: " \(l) ", with: " "); d.parole.append(l) }
        for p in t.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init) where p.count > 1 && !inutili.contains(p) && !d.parole.contains(p) { d.parole.append(p) }
        return d
    }
}

public enum Ricerca {
    static let sicurezza: UInt8 = 30

    /// Le voci che rispondono alla domanda, dalla più pertinente; a parità, dalla più recente.
    /// `vicine` risponde alle parole che sono nomi di luoghi: vero se la voce è stata scattata lì.
    public static func trova(_ d: Domanda, _ voci: [Voce], analisi: [String: Analisi], contenuti: [String: Contenuto], calendario c: Calendar, vicine: [String: @Sendable (Voce) -> Bool] = [:]) -> [String] {
        guard !d.vuota else { return [] }
        let temi = d.parole.map { ($0, Vocabolario.temi(per: $0)) }
        var esito: [(id: String, voto: Double, data: Date)] = []
        for v in voci {
            guard d.tipi.allSatisfy({ è(v, $0, analisi[v.id]) }) else { continue }
            if let m = d.minimo, v.peso < m { continue }
            if !d.anni.isEmpty || !d.mesi.isEmpty || d.periodo != nil {
                guard let data = v.data else { continue }
                if let p = d.periodo, !p.contains(data) { continue }
                let x = c.dateComponents([.year, .month], from: data)
                if !d.mesi.isEmpty, !d.mesi.contains(x.month!) { continue }
                if !d.anni.isEmpty, !d.anni.contains(x.year!) { continue }
            }
            var voto = 0.0, tutte = true
            let k = contenuti[v.id]
            for (p, t) in temi {
                var migliore = 0.0
                if let k {
                    for x in t { if let s = k.temi[x], s >= sicurezza { migliore = max(migliore, Double(s) / 100) } }
                    if !k.testo.isEmpty, contiene(k.testo, p) { migliore = max(migliore, 0.95) }
                }
                if let vicino = vicine[p], vicino(v) { migliore = max(migliore, 0.9) }
                if migliore == 0 { tutte = false; break }
                voto += migliore
            }
            if tutte { esito.append((v.id, d.pesanti ? Double(v.peso) : voto, v.data ?? .distantPast)) }
        }
        // Differenze minime di sicurezza non devono mescolare le date.
        return esito.sorted { a, b in
            let x = d.pesanti ? a.voto : (a.voto * 5).rounded(), y = d.pesanti ? b.voto : (b.voto * 5).rounded()
            return (x, a.data, a.id) > (y, b.data, b.id)
        }.map(\.id)
    }

    /// Le parole che non sono argomenti conosciuti: potrebbero essere luoghi, da chiedere alle mappe.
    public static func sconosciute(_ d: Domanda) -> [String] { d.parole.filter { Vocabolario.temi(per: $0).isEmpty } }

    /// Il testo salvato è già liscio. Le parole corte devono essere intere: "bar" non deve trovare "barca".
    static func contiene(_ testo: String, _ p: String) -> Bool {
        guard p.count >= 2 else { return false }
        var da = testo.startIndex
        while let r = testo.range(of: p, range: da..<testo.endIndex) {
            let prima = r.lowerBound == testo.startIndex || !testo[testo.index(before: r.lowerBound)].isLetter
            let dopo = r.upperBound == testo.endIndex || !testo[r.upperBound].isLetter
            if prima, dopo || p.count >= 5 { return true }
            da = r.upperBound
        }
        return false
    }

    private static func è(_ v: Voce, _ t: Domanda.Tipo, _ a: Analisi?) -> Bool {
        switch t {
        case .video: v.video; case .foto: !v.video; case .screenshot: v.tratti.contains(.screenshot); case .registrazione: v.tratti.contains(.registrazioneSchermo)
        case .selfie: v.tratti.contains(.selfie); case .live: v.tratti.contains(.live); case .panorama: v.tratti.contains(.panorama); case .ritratto: v.tratti.contains(.ritratto)
        case .preferita: v.preferita; case .ricevuta: v.tratti.contains(.ricevuta); case .difettosa: a?.difetto != nil; case .persone: (a?.volti ?? 0) > 0
        }
    }

    /// Gli argomenti presenti davvero nella libreria, dal più ricco, ognuno con le sue voci.
    public static func argomenti(_ voci: [Voce], analisi: [String: Analisi], contenuti: [String: Contenuto], minimo: Int = 3) -> [(argomento: Vocabolario.Argomento, voci: [String])] {
        var g: [String: [String]] = [:]
        let perTema: [String: [Vocabolario.Argomento]] = Vocabolario.argomenti.reduce(into: [:]) { r, a in for t in a.temi { r[t, default: []].append(a) } }
        for v in voci where v.tratti.isDisjoint(with: [.screenshot, .registrazioneSchermo]) {
            var suoi = Set<String>()
            for (t, s) in contenuti[v.id]?.temi ?? [:] where s >= 45 { for a in perTema[t] ?? [] { suoi.insert(a.nome) } }
            if (analisi[v.id]?.volti ?? 0) > 0 { suoi.insert("Persone") }
            for n in suoi { g[n, default: []].append(v.id) }
        }
        return Vocabolario.argomenti.compactMap { a in g[a.nome].flatMap { $0.count >= minimo ? (a, $0) : nil } }.sorted { ($0.voci.count, $1.argomento.nome) > ($1.voci.count, $0.argomento.nome) }
    }
}
