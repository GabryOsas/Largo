import Foundation

/// La casella vera. Si leggono solo le intestazioni e il peso, mai il testo; si sposta nel cestino, mai oltre.
public struct Gmail: Cassetta {
    private static let base = "https://gmail.googleapis.com/gmail/v1/users/me"
    private static let righe = ["From", "Subject", "List-Unsubscribe", "List-Unsubscribe-Post", "DKIM-Signature", "Authentication-Results"]
    /// Il limite di Google è 6.000 unità al minuto: ne restano un po' per chi usa Gmail intanto.
    public static let alMinuto = 5_400
    let cliente: Cliente
    public init(_ c: Cliente) { cliente = c }

    private struct Profilo: Decodable { var emailAddress: String }
    private struct Elenco: Decodable { struct Voce: Decodable { var id: String }; var messages: [Voce]?, nextPageToken: String? }
    private struct Grezzo: Decodable {
        struct Riga: Decodable { var name: String, value: String? }; struct Corpo: Decodable { var headers: [Riga]? }
        var id: String, labelIds: [String]?, internalDate: String?, sizeEstimate: Int64?, payload: Corpo?
    }

    public func indirizzo() async throws -> String { try await cliente.chiedi(Richiesta(Richiesta.url(Self.base + "/profile", [("fields", "emailAddress")])), costo: 1, Profilo.self).emailAddress }

    private func cerca(_ q: String, _ quanti: Int, _ pagina: String?) async throws -> Elenco {
        try await cliente.chiedi(Richiesta(Richiesta.url(Self.base + "/messages", [("q", q), ("maxResults", "\(quanti)"), ("pageToken", pagina), ("fields", "messages/id,nextPageToken")])), costo: 5)
    }
    public func elenco(_ f: Filtro, pagina: String?) async throws -> (ids: [String], prossima: String?) { let e = try await cerca(f.testo, 500, pagina); return ((e.messages ?? []).map(\.id), e.nextPageToken) }
    public func haScritto(a m: Mittente) async throws -> Bool { try await cerca("in:sent to:\(m.indirizzo)", 1, nil).messages?.isEmpty == false }

    public func leggi(_ id: String) async throws -> Messaggio {
        let u = Richiesta.url(Self.base + "/messages/" + Richiesta.codifica(id), [("format", "metadata")] + Self.righe.map { ("metadataHeaders", $0) } + [("fields", "id,labelIds,internalDate,sizeEstimate,payload/headers")])
        let g: Grezzo = try await cliente.chiedi(Richiesta(u), costo: 20)
        guard let ms = g.internalDate.flatMap(Double.init) else { throw Guasto.illeggibile("senza data") }
        let h = (g.payload?.headers ?? []).map { (nome: $0.name, valore: $0.value ?? "") }
        func una(_ n: String) -> String? { h.first { $0.nome.caseInsensitiveCompare(n) == .orderedSame }?.valore }
        return Messaggio(id: g.id, mittente: una("From").flatMap { Mittente($0) }, oggetto: Codificate.sciogli(una("Subject") ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " "),
                         data: Date(timeIntervalSince1970: ms / 1000), byte: g.sizeEstimate ?? 0, etichette: Set(g.labelIds ?? []), iscrizione: Iscrizione.leggi(h))
    }

    private struct Cambio: Encodable { var ids: [String], addLabelIds: [String]?, removeLabelIds: [String]? }
    private func cambia(_ ids: [String], metti: [String]? = nil, togli: [String]? = nil) async throws {
        for da in stride(from: 0, to: ids.count, by: 1_000) {
            let c = try JSONEncoder().encode(Cambio(ids: Array(ids[da..<min(ids.count, da + 1_000)]), addLabelIds: metti, removeLabelIds: togli))
            try await cliente.manda(Richiesta(URL(string: Self.base + "/messages/batchModify")!, metodo: "POST", corpo: c, tipo: "application/json"), costo: 50)
        }
    }
    public func cestina(_ ids: [String]) async throws { try await cambia(ids, metti: ["TRASH"]) }
    public func ripristina(_ ids: [String]) async throws { try await cambia(ids, togli: ["TRASH"]) }
}

/// La richiesta di disiscrizione della RFC 8058: un modulo con una riga sola, senza credenziali. L'app non segue i reindirizzamenti e non manda cookie.
extension Iscrizione {
    public var richiesta: Richiesta? { if case let .unTocco(u) = self { Richiesta(u, metodo: "POST", corpo: Data("List-Unsubscribe=One-Click".utf8), tipo: "application/x-www-form-urlencoded") } else { nil } }
}
