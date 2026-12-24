import Foundation

public struct Persona: Identifiable, Hashable, Sendable {
    public var id: String
    public var nome: String, cognome: String, azienda: String
    public var telefoni: [String], email: [String]
    public var foto: Bool
    /// Quanti altri campi sono compilati (indirizzi, compleanno, note).
    public var altri: Int
    public init(id: String, nome: String = "", cognome: String = "", azienda: String = "", telefoni: [String] = [], email: [String] = [], foto: Bool = false, altri: Int = 0) {
        self.id = id; self.nome = nome; self.cognome = cognome; self.azienda = azienda
        self.telefoni = telefoni; self.email = email; self.foto = foto; self.altri = altri
    }
    public var completo: String {
        let n = [nome, cognome].filter { !$0.isEmpty }.joined(separator: " ")
        return n.isEmpty ? (azienda.isEmpty ? (telefoni.first ?? email.first ?? "Senza nome") : azienda) : n
    }
}

public struct Doppione: Identifiable, Hashable, Sendable {
    public enum Certezza: Int, Sendable { case soloNome = 0, certo = 1 }
    public var id: String { persone[0].id }
    /// La prima è la scheda più completa: è quella che resta.
    public var persone: [Persona]
    public var certezza: Certezza
}

public enum Contatti {
    /// Numero ridotto alle cifre che lo identificano: "+39 333 123 4567", "0039 3331234567" e "333 1234567" sono lo stesso.
    public static func numero(_ s: String, prefisso: String = "39") -> String? {
        var c = s.filter { $0.isNumber && $0.isASCII }
        let internazionale = s.trimmingCharacters(in: .whitespaces).hasPrefix("+")
        if !internazionale, c.hasPrefix("00") { c.removeFirst(2) } else if !internazionale, c.count >= 6 { c = prefisso + c }
        // Numeri brevi (112, servizi) non identificano una persona.
        return c.count >= 8 ? c : nil
    }

    static func nome(_ p: Persona) -> String? {
        let n = "\(p.nome) \(p.cognome)".folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it"))
        let parole = n.split { !$0.isLetter && !$0.isNumber }.map(String.init).sorted()
        // Un nome solo ("Marco") non basta: di Marco se ne conoscono tanti.
        return parole.count >= 2 ? parole.joined(separator: " ") : nil
    }

    public static func doppioni(_ persone: [Persona]) -> [Doppione] {
        var padre = Array(persone.indices)
        func radice(_ i: Int) -> Int { var x = i; while padre[x] != x { padre[x] = padre[padre[x]]; x = padre[x] }; return x }
        func simile(_ a: Int, _ b: Int) -> Bool {
            // Stesso numero ma nomi diversi: può essere il fisso di casa. Uniti solo se un nome manca o si contengono.
            guard let x = nome(persone[a]), let y = nome(persone[b]) else {
                let (p, q) = (persone[a].nome.lowercased(), persone[b].nome.lowercased())
                return p.isEmpty || q.isEmpty || p == q || p.split(separator: " ").first == q.split(separator: " ").first
            }
            let (px, py) = (Set(x.split(separator: " ")), Set(y.split(separator: " ")))
            return px.isSubset(of: py) || py.isSubset(of: px)
        }
        var primi: [String: [Int]] = [:]
        var membri = Dictionary(uniqueKeysWithValues: persone.indices.map { ($0, [$0]) })
        for (i, p) in persone.enumerated() {
            let chiavi = Set(p.telefoni.compactMap { numero($0).map { "t" + $0 } } + p.email.filter { $0.contains("@") }.map { "e" + $0.lowercased().trimmingCharacters(in: .whitespaces) })
            for k in chiavi {
                for j in primi[k] ?? [] where simile(i, j) {
                    let (a, b) = (radice(i), radice(j))
                    // Una scheda senza nome non deve fare da ponte fra due persone diverse.
                    guard a != b, membri[a]!.allSatisfy({ x in membri[b]!.allSatisfy { simile(x, $0) } }) else { continue }
                    padre[a] = b; membri[b]! += membri[a]!; membri[a] = nil
                }
                primi[k, default: []].append(i)
            }
        }
        var gruppi: [Int: [Int]] = [:]
        for i in persone.indices { gruppi[radice(i), default: []].append(i) }
        var esito = gruppi.values.filter { $0.count > 1 }.map { Doppione(persone: $0.map { persone[$0] }.sorted(by: piuCompleta), certezza: .certo) }

        // Stesso nome e cognome ma nessun recapito in comune: si segnala, senza darlo per certo.
        var nomi: [String: [Int]] = [:]
        for (r, g) in gruppi { if let n = g.lazy.compactMap({ nome(persone[$0]) }).first { nomi[n, default: []].append(r) } }
        for g in nomi.values where g.count > 1 {
            esito.append(Doppione(persone: g.map { gruppi[$0]!.map { persone[$0] }.sorted(by: piuCompleta)[0] }.sorted(by: piuCompleta), certezza: .soloNome))
        }
        return esito.sorted { ($0.certezza.rawValue, $1.persone[0].completo, $1.id) > ($1.certezza.rawValue, $0.persone[0].completo, $0.id) }
    }

    static func piuCompleta(_ a: Persona, _ b: Persona) -> Bool {
        func v(_ p: Persona) -> Int { p.telefoni.count * 2 + p.email.count * 2 + (p.foto ? 3 : 0) + (p.cognome.isEmpty ? 0 : 2) + (p.nome.isEmpty ? 0 : 2) + p.altri }
        return (v(a), b.id) > (v(b), a.id)
    }

    /// Recapiti da aggiungere alla scheda che resta, senza ripetere quelli che ha già.
    public static func mancanti(_ d: Doppione) -> (telefoni: [String], email: [String]) {
        let resta = d.persone[0]
        var t = Set(resta.telefoni.map { numero($0) ?? $0 }), e = Set(resta.email.map { $0.lowercased() })
        var nt: [String] = [], ne: [String] = []
        for p in d.persone.dropFirst() {
            for x in p.telefoni where t.insert(numero(x) ?? x).inserted { nt.append(x) }
            for x in p.email where e.insert(x.lowercased()).inserted { ne.append(x) }
        }
        return (nt, ne)
    }
}

public struct Documento: Identifiable, Hashable, Sendable {
    public var id: String { percorso }
    public var percorso: String, nome: String
    public var byte: Int64
    public var modificato: Date
    /// Dove sta un file di iCloud Drive.
    public enum Nuvola: Sendable { case no, caricato, inAttesa, soloLi }
    public var nuvola: Nuvola
    public init(percorso: String, nome: String, byte: Int64, modificato: Date, nuvola: Nuvola = .no) { self.percorso = percorso; self.nome = nome; self.byte = byte; self.modificato = modificato; self.nuvola = nuvola }
}

public enum Documenti {
    /// File identici. Si calcola l'impronta completa solo dei file con la stessa dimensione e lo stesso inizio.
    public static func doppi(_ file: [Documento], inizio: (Documento) -> String?, completa: (Documento) -> String?) -> [[Documento]] {
        var esito: [[Documento]] = []
        for (dim, g) in Dictionary(grouping: file, by: \.byte) where dim > 0 && g.count > 1 {
            let primi = Dictionary(grouping: g.compactMap { d in inizio(d).map { ($0, d) } }, by: \.0)
            for p in primi.values where p.count > 1 {
                let interi = Dictionary(grouping: p.compactMap { x in completa(x.1).map { ($0, x.1) } }, by: \.0)
                for u in interi.values where u.count > 1 { esito.append(u.map(\.1).sorted(by: originale)) }
            }
        }
        return esito.sorted { ($0[0].byte * Int64($0.count - 1), $1[0].percorso) > ($1[0].byte * Int64($1.count - 1), $0[0].percorso) }
    }

    /// File già al sicuro su iCloud e fermi da tre mesi: togliendo la copia dall'iPhone si libera spazio e non si perde niente.
    public static func daLasciareSuICloud(_ file: [Documento], adesso: Date) -> [Documento] {
        file.filter { $0.nuvola == .caricato && $0.byte >= 5_000_000 && $0.modificato < adesso.addingTimeInterval(-90 * 86_400) }.sorted { ($0.byte, $1.percorso) > ($1.byte, $0.percorso) }
    }

    /// L'originale è quello senza "copia" o "(2)" nel nome, poi il più vecchio.
    static func originale(_ a: Documento, _ b: Documento) -> Bool { (copia(a.nome) ? 1 : 0, a.modificato, a.percorso) < (copia(b.nome) ? 1 : 0, b.modificato, b.percorso) }
    static func copia(_ nome: String) -> Bool {
        let n = (nome as NSString).deletingPathExtension.lowercased()
        return n.hasPrefix("copia di ") || n.hasPrefix("copy of ") || n.range(of: #"( copia| copy|\(\d+\)|[ -]\d)$"#, options: .regularExpression) != nil
    }
}

/// Copie identiche di foto e video.
public enum Copie {
    /// Prima si guardano peso e misure, che non costano nulla. L'impronta del file intero si calcola solo per chi coincide.
    public static func candidate(_ voci: [Voce]) -> [[Voce]] {
        struct K: Hashable { var b: Int64, w: Int, h: Int }
        return Dictionary(grouping: voci.filter { ($0.byte ?? 0) > 0 }) { K(b: $0.byte!, w: min($0.larghezza, $0.altezza), h: max($0.larghezza, $0.altezza)) }
            .values.filter { $0.count > 1 }.sorted { ($0[0].byte!, $0[0].id) > ($1[0].byte!, $1[0].id) }
    }

    /// Resta la preferita, poi quella con la data più vecchia.
    public static func gruppo(_ v: [Voce]) -> Gruppo {
        let o = v.sorted { a, b in (a.protetta ? 0 : 1, a.data ?? .distantFuture, a.id) < (b.protetta ? 0 : 1, b.data ?? .distantFuture, b.id) }
        return Gruppo(voci: o.map(\.id), migliore: o[0].id, motivi: o[0].preferita ? [.preferita] : [], stessaImmagine: true)
    }
}
