import Foundation

public enum Categoria: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case copie, simili, video, screenshot, registrazioni, difettose, ricevute, servizio, live, proposte
    public var id: String { rawValue }
}

/// Cosa c'è nella libreria che vale la pena riguardare, con quanto pesa.
public struct Inventario: Sendable, Equatable {
    public struct Parte: Sendable, Equatable {
        /// Per copie e simili sono solo quelle in più, non la foto da tenere.
        public var voci: [String] = []
        public var byte: Int64 = 0
        public var esatto = true
        public var vuota: Bool { voci.isEmpty }
    }

    public private(set) var parti: [Categoria: Parte] = [:]
    public private(set) var simili: [Gruppo] = []
    public private(set) var copie: [Gruppo] = []
    /// Somma senza contare due volte chi sta in più categorie. Video e Live Photo sono esclusi: pesano, ma non sono scarti.
    public private(set) var daRivedere: Int64 = 0

    public static let videoPesante: Int64 = 40_000_000

    public init() {}
    public subscript(_ c: Categoria) -> Parte { parti[c] ?? Parte() }

    /// I gruppi su cui c'è ancora da scegliere, secondo le scelte fatte finora.
    public static func gruppi(simili: [Gruppo], copie: [Gruppo], voce: (String) -> Voce?, analisi: (String) -> Analisi?, scelta: (String) -> Scelta) -> (copie: [Gruppo], simili: [Gruppo]) {
        func vivi(_ gruppi: [Gruppo]) -> [Gruppo] {
            gruppi.compactMap { g in
                let resto = g.voci.filter { voce($0) != nil && scelta($0) != .elimina }
                // Se le hai già tenute tutte, la domanda ha avuto risposta.
                guard resto.count > 1, !resto.allSatisfy({ scelta($0) == .tieni }) else { return nil }
                guard resto.count < g.voci.count else { return g }
                if resto.contains(g.migliore) { return Gruppo(voci: resto, migliore: g.migliore, motivi: g.motivi, stessaImmagine: g.stessaImmagine) }
                let (m, perche) = Migliore.scegli(resto.map { (voce($0)!, analisi($0) ?? Analisi(modifica: .distantPast)) })
                return Gruppo(voci: resto, migliore: m, motivi: perche, stessaImmagine: g.stessaImmagine)
            }
        }
        let c = vivi(copie), giaCopie = Set(c.flatMap(\.voci))
        // Un gruppo di sole copie identiche non va mostrato due volte.
        return (c, vivi(simili).filter { g in !g.voci.allSatisfy(giaCopie.contains) })
    }

    public init(voci: [Voce], analisi: [String: Analisi], simili tuttiSimili: [Gruppo], copie tutteCopie: [Gruppo], proposte: [String], scelta: (String) -> Scelta) {
        let mappa = Dictionary(voci.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        (copie, simili) = Self.gruppi(simili: tuttiSimili, copie: tutteCopie, voce: { mappa[$0] }, analisi: { analisi[$0] }, scelta: scelta)

        func inPiu(_ g: [Gruppo]) -> [String] { g.flatMap { $0.superflue { mappa[$0] } } }
        var liste: [Categoria: [String]] = [.copie: inPiu(copie), .simili: inPiu(simili)]
        for v in voci where !v.tratti.contains(.interna) {
            let s = scelta(v.id)
            if s == .elimina { continue }
            if v.video, v.peso >= Self.videoPesante, !v.tratti.contains(.registrazioneSchermo) { liste[.video, default: []].append(v.id) }
            if v.tratti.contains(.live), !v.protetta { liste[.live, default: []].append(v.id) }
            if s == .tieni || v.protetta { continue }
            let a = analisi[v.id]
            if v.tratti.contains(.registrazioneSchermo) { liste[.registrazioni, default: []].append(v.id) }
            else if v.tratti.contains(.screenshot) { liste[.screenshot, default: []].append(v.id) }
            else if !v.video, a?.difetto != nil { liste[.difettose, default: []].append(v.id) }
            else if v.tratti.contains(.ricevuta) { liste[.ricevute, default: []].append(v.id) }
            else if !v.video, a?.servizio == true { liste[.servizio, default: []].append(v.id) }
        }
        liste[.proposte] = proposte.filter { mappa[$0].map { !$0.protetta } ?? false && scelta($0) == .nessuna }

        for (c, ids) in liste {
            var ordinati = ids
            if c == .video || c == .live || c == .registrazioni { ordinati.sort { (mappa[$0]!.peso, $0) > (mappa[$1]!.peso, $1) } }
            let v = ordinati.compactMap { mappa[$0] }
            let byte = v.reduce(Int64(0)) { $0 + (c == .live ? $1.movimento : $1.peso) }
            parti[c] = Parte(voci: ordinati, byte: byte, esatto: v.allSatisfy { $0.byte != nil })
        }
        var visti = Set<String>()
        for c in [Categoria.copie, .simili, .screenshot, .registrazioni, .difettose, .ricevute, .proposte] {
            for id in self[c].voci where visti.insert(id).inserted { daRivedere += mappa[id]!.peso }
        }
    }
}
