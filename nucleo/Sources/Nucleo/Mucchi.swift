import Foundation

/// Una cosa sola da decidere, fuori dalle foto: tutta la posta di un mittente, i codici scaduti, un allegato pesante, le copie di un file.
public struct Mucchio: Identifiable, Hashable, Codable, Sendable {
    public enum Genere: Hashable, Codable, Sendable { case mittente(Mazzetto), codici([Messaggio]), messaggio(Messaggio), copie([FileDrive]), file(FileDrive) }
    public var id: String
    public var genere: Genere
    public init(_ g: Genere) {
        genere = g
        id = switch g { case let .mittente(m): m.id; case .codici: "codici"; case let .messaggio(m): "mail|" + m.id; case let .copie(f): "copie|" + f[0].id; case let .file(f): "file|" + f.id }
    }

    public var titolo: String {
        switch genere {
        case let .mittente(m): m.mittente.titolo
        case .codici: "Tutti i codici scaduti"
        case let .messaggio(m): m.oggetto.isEmpty ? "Senza oggetto" : m.oggetto
        case let .copie(f): f[0].nome
        case let .file(f): f.nome
        }
    }
    /// Quanti messaggi o file se ne vanno. Delle copie il primo resta.
    public var quanti: Int { switch genere { case let .mittente(m): m.messaggi.count; case let .codici(m): m.count; case let .copie(f): f.count - 1; case .messaggio, .file: 1 } }
    public var byte: Int64 {
        switch genere {
        case let .mittente(m): m.byte
        case let .codici(m): m.reduce(0) { $0 + $1.byte }
        case let .messaggio(m): m.byte
        case let .copie(f): f.dropFirst().reduce(0) { $0 + $1.byte }
        case let .file(f): f.byte
        }
    }
    /// Falso se il peso è stimato: allora si scrive "circa".
    public var esatto: Bool { if case let .mittente(m) = genere { m.esatto } else { true } }
    public var peso: String { (esatto ? "" : "circa ") + Formati.byte(byte) }

    /// Qualche riga per capire di che cosa si tratta, senza ripetizioni.
    public var esempi: [String] {
        let t: [String] = switch genere { case let .mittente(m): m.campione.map(\.oggetto); case let .codici(m): m.map { ($0.mittente?.titolo ?? "") + ": " + $0.oggetto }; case .messaggio, .file: []; case let .copie(f): f.dropFirst().map(\.nome) }
        var visti = Set<String>(); return Array(t.filter { !$0.isEmpty && visti.insert($0.lowercased()).inserted }.prefix(4))
    }
    public var iscrizione: Iscrizione { if case let .mittente(m) = genere { m.iscrizione } else { .nessuna } }

    public func sotto(_ calendario: Calendar = .current) -> String {
        func anno(_ d: Date) -> Int { calendario.component(.year, from: d) }
        switch genere {
        case let .mittente(m):
            // Le date vengono dai messaggi letti: dicono da quando, non pretendono di essere complete.
            let a = m.campione.map { anno($0.data) }, da = a.min(), fino = a.max()
            return Formati.quanti(quanti, "mail", "mail") + (da.map { d in d == fino ? ", \(d)" : ", dal \(d) al \(fino!)" } ?? "")
        case let .codici(m): return Formati.quanti(quanti, "mail", "mail") + (m.first?.mittente.map { ", da \($0.titolo)" } ?? "") + (Set(m.compactMap(\.mittente?.indirizzo)).count > 1 ? " e altri" : "")
        case let .messaggio(m): return (m.mittente?.titolo ?? "") + ", \(anno(m.data))"
        case let .copie(f): return Formati.quanti(f.count - 1, "copia in più", "copie in più")
        case let .file(f): return (f.visto == nil ? "Mai aperto, del \(anno(f.creato))" : "Fermo dal \(anno(f.toccato))") + (f.condiviso ? ", condiviso: sparisce anche per gli altri" : "")
        }
    }
}

public struct SezioneMucchi: Identifiable, Hashable, Codable, Sendable {
    public var id: String { titolo }
    public var titolo: String, nota: String?, mucchi: [Mucchio]
    public init(_ titolo: String, nota: String? = nil, _ mucchi: [Mucchio]) { self.titolo = titolo; self.nota = nota; self.mucchi = mucchi }
}

/// Le scelte su un servizio: si segna, si torna indietro, e solo dal riepilogo si sposta qualcosa.
public struct Scrutinio: Sendable {
    public private(set) var sezioni: [SezioneMucchi] = []
    public private(set) var scelte: [String: Scelta] = [:]
    private var storia: [(id: String, prima: Scelta)] = []
    public init() {}
    /// Quello che era già stato letto l'ultima volta, con le scelte fatte.
    public init(sezioni: [SezioneMucchi], scelte: [String: Scelta]) { self.sezioni = sezioni; self.scelte = scelte }

    public var tutti: [Mucchio] { sezioni.flatMap(\.mucchi) }
    /// Dal più pesante, le cose senza una scelta.
    public var daVedere: [Mucchio] { tutti.filter { scelta($0.id) == .nessuna }.sorted { ($0.byte, $1.id) > ($1.byte, $0.id) } }
    public var scelti: [Mucchio] { tutti.filter { scelta($0.id) == .elimina }.sorted { ($0.byte, $1.id) > ($1.byte, $0.id) } }
    public func scelta(_ id: String) -> Scelta { scelte[id] ?? .nessuna }
    public var annullabile: Bool { !storia.isEmpty }
    /// Quanto è già stato deciso, da 0 a 1, secondo il peso.
    public var fatto: Double { let t = tutti, b = t.reduce(0) { $0 + $1.byte }; return b == 0 ? 0 : Double(t.filter { scelta($0.id) != .nessuna }.reduce(0) { $0 + $1.byte }) / Double(b) }

    /// Mentre la lettura va avanti i mucchi crescono: le scelte già fatte restano.
    public mutating func metti(_ s: [SezioneMucchi]) { sezioni = s.filter { !$0.mucchi.isEmpty } }

    public mutating func decidi(_ id: String, _ s: Scelta) { storia.append((id, scelta(id))); scelte[id] = s == .nessuna ? nil : s }
    /// Torna alla scelta di prima e dice su che cosa.
    @discardableResult public mutating func annulla() -> (id: String, era: Scelta)? {
        guard let u = storia.popLast() else { return nil }
        let era = scelta(u.id); scelte[u.id] = u.prima == .nessuna ? nil : u.prima; return (u.id, era)
    }

    /// Quello che è finito nel cestino esce dagli elenchi, e non si può più annullare da qui.
    public mutating func togli(_ ids: Set<String>) {
        sezioni = sezioni.map { SezioneMucchi($0.titolo, nota: $0.nota, $0.mucchi.filter { !ids.contains($0.id) }) }.filter { !$0.mucchi.isEmpty }
        for i in ids { scelte[i] = nil }; storia.removeAll { ids.contains($0.id) }
    }

    /// Le sezioni della posta e quelle di Drive, sempre nello stesso ordine.
    public static func posta(pubblicita: [Mazzetto], avvisi: [Mazzetto], codici: [Messaggio], pesanti: [Messaggio]) -> [SezioneMucchi] {
        [SezioneMucchi("Pubblicità e notifiche", pubblicita.map { Mucchio(.mittente($0)) }), SezioneMucchi("Codici usa e getta", codici.isEmpty ? [] : [Mucchio(.codici(codici))]),
         SezioneMucchi("Allegati pesanti", pesanti.map { Mucchio(.messaggio($0)) }), SezioneMucchi("Avvisi di più di un anno fa", nota: "Guardali prima: possono esserci conferme che ti servono.", avvisi.map { Mucchio(.mittente($0)) })]
    }
    public static func drive(_ p: Pulizia) -> [SezioneMucchi] {
        [SezioneMucchi("File doppi", p.doppi.map { Mucchio(.copie($0)) }), SezioneMucchi("File grandi", p.grandi.map { Mucchio(.file($0)) }), SezioneMucchi("Fermi da più di un anno", p.fermi.map { Mucchio(.file($0)) })]
    }
}
