import Foundation

/// Un file di Google Drive.
public struct FileDrive: Identifiable, Hashable, Codable, Sendable {
    public var id: String, nome: String, tipo: String
    /// Lo spazio che toglie davvero, versioni precedenti comprese.
    public var byte: Int64
    /// L'impronta che Drive calcola da sé. I documenti di Google non ce l'hanno.
    public var impronta: String?
    public var creato: Date, modificato: Date
    /// L'ultima volta che l'hai aperto. Manca se non l'hai mai fatto.
    public var visto: Date?
    public var mio: Bool, cestinabile: Bool, condiviso: Bool, speciale: Bool
    public var link: URL?
    public init(id: String, nome: String, tipo: String = "application/pdf", byte: Int64, impronta: String? = nil, creato: Date, modificato: Date, visto: Date? = nil, mio: Bool = true, cestinabile: Bool = true, condiviso: Bool = false, speciale: Bool = false, link: URL? = nil) {
        self.id = id; self.nome = nome; self.tipo = tipo; self.byte = byte; self.impronta = impronta; self.creato = creato; self.modificato = modificato; self.visto = visto
        self.mio = mio; self.cestinabile = cestinabile; self.condiviso = condiviso; self.speciale = speciale; self.link = link
    }
    /// L'ultimo segno di vita: modificato, creato o guardato.
    public var toccato: Date { max(modificato, max(creato, visto ?? .distantPast)) }
}

public struct SpazioDrive: Codable, Sendable, Equatable {
    /// Manca per chi ha spazio senza limiti.
    public var totale: Int64?
    public var usato: Int64, drive: Int64, cestino: Int64
    public init(totale: Int64?, usato: Int64, drive: Int64, cestino: Int64) { self.totale = totale; self.usato = usato; self.drive = drive; self.cestino = cestino }
}

public protocol Deposito: Sendable {
    func spazio() async throws -> SpazioDrive
    func elenco(pagina: String?) async throws -> (file: [FileDrive], prossima: String?)
    func cestina(_ id: String) async throws
    func ripristina(_ id: String) async throws
}

/// Che cosa si può togliere da Drive. Nessun file compare in due elenchi.
public struct Pulizia: Sendable, Equatable {
    /// File identici: il primo resta, gli altri sono copie.
    public var doppi: [[FileDrive]] = []
    public var grandi: [FileDrive] = []
    /// Fermi da più di un anno: né modificati né aperti.
    public var fermi: [FileDrive] = []

    public init() {}
    public init(_ tutti: [FileDrive], adesso: Date) {
        // Solo i file tuoi occupano il tuo spazio, e quelli con la stella si lasciano stare.
        let buoni = tutti.filter { $0.mio && $0.cestinabile && $0.byte > 0 }
        for (k, g) in Dictionary(grouping: buoni.filter { $0.impronta?.isEmpty == false }, by: { "\($0.impronta!)|\($0.byte)" }) where g.count > 1 && !k.isEmpty {
            let o = g.sorted(by: Self.resta)
            // Una copia con la stella o condivisa serve a qualcuno: resta anche lei.
            let via = o.dropFirst().filter { !$0.speciale && !$0.condiviso }
            if !via.isEmpty { doppi.append([o[0]] + via) }
        }
        doppi.sort { ($0[0].byte * Int64($0.count - 1), $1[0].id) > ($1[0].byte * Int64($1.count - 1), $0[0].id) }
        let gia = Set(doppi.flatMap { $0.map(\.id) }), liberi = buoni.filter { !gia.contains($0.id) && !$0.speciale }
        grandi = Array(liberi.filter { $0.byte >= 50_000_000 }.sorted(by: Self.pesa).prefix(100))
        let anno = adesso.addingTimeInterval(-365 * 86_400), presi = Set(grandi.map(\.id))
        fermi = Array(liberi.filter { !presi.contains($0.id) && $0.byte >= 1_000_000 && $0.toccato < anno }.sorted(by: Self.pesa).prefix(200))
    }

    private static func pesa(_ a: FileDrive, _ b: FileDrive) -> Bool { (a.byte, b.id) > (b.byte, a.id) }
    /// Resta quello con la stella, poi quello condiviso, poi quello senza "copia" nel nome, poi il più vecchio.
    private static func resta(_ a: FileDrive, _ b: FileDrive) -> Bool {
        func v(_ f: FileDrive) -> (Int, Int, Int, Date, String) { (f.speciale ? 0 : 1, f.condiviso ? 0 : 1, Documenti.copia(f.nome) ? 1 : 0, f.creato, f.id) }
        return v(a) < v(b)
    }

    public static func leggi(_ d: any Deposito, adesso: Date = Date(), avviso: @Sendable (Int) async -> Void = { _ in }) async throws -> Pulizia {
        var file: [FileDrive] = [], pagina: String?, visti = Set<String>()
        repeat {
            try Task.checkCancellation()
            let e = try await d.elenco(pagina: pagina)
            file += e.file.filter { visti.insert($0.id).inserted }; pagina = e.prossima; await avviso(file.count)
        } while pagina != nil
        return Pulizia(file, adesso: adesso)
    }
}

/// Il Drive vero: si leggono nomi, pesi e date, mai il contenuto. Si sposta nel cestino, mai oltre.
public struct Drive: Deposito {
    private static let base = "https://www.googleapis.com/drive/v3"
    public static let alMinuto = 60_000
    private static let campi = "id,name,mimeType,quotaBytesUsed,sha256Checksum,md5Checksum,createdTime,modifiedTime,viewedByMeTime,ownedByMe,capabilities/canTrash,shared,starred,webViewLink"
    let cliente: Cliente
    public init(_ c: Cliente) { cliente = c }

    // I numeri lunghi arrivano come testo.
    private struct Quota: Decodable { struct Dentro: Decodable { var limit: String?, usage: String?, usageInDrive: String?, usageInDriveTrash: String? }; var storageQuota: Dentro }
    private struct Elenco: Decodable { var files: [Grezzo]?, nextPageToken: String? }
    private struct Grezzo: Decodable {
        struct Puo: Decodable { var canTrash: Bool? }
        var id: String, name: String, mimeType: String, quotaBytesUsed: String?, sha256Checksum: String?, md5Checksum: String?, createdTime: String?, modifiedTime: String?, viewedByMeTime: String?, ownedByMe: Bool?, capabilities: Puo?, shared: Bool?, starred: Bool?, webViewLink: String?
    }

    public func spazio() async throws -> SpazioDrive {
        let q = try await cliente.chiedi(Richiesta(Richiesta.url(Self.base + "/about", [("fields", "storageQuota")])), costo: 1, Quota.self).storageQuota
        return SpazioDrive(totale: q.limit.flatMap { Int64($0) }, usato: q.usage.flatMap { Int64($0) } ?? 0, drive: q.usageInDrive.flatMap { Int64($0) } ?? 0, cestino: q.usageInDriveTrash.flatMap { Int64($0) } ?? 0)
    }

    public func elenco(pagina: String?) async throws -> (file: [FileDrive], prossima: String?) {
        let e: Elenco = try await cliente.chiedi(Richiesta(Richiesta.url(Self.base + "/files", [("q", "trashed = false and 'me' in owners and mimeType != 'application/vnd.google-apps.folder'"), ("spaces", "drive"), ("pageSize", "1000"), ("pageToken", pagina), ("fields", "nextPageToken,files(\(Self.campi))")])), costo: 100)
        // Senza una data non si può dire che un file sia vecchio: chi non ce l'ha resta fuori.
        return ((e.files ?? []).compactMap { g in
            guard let c = g.createdTime.flatMap(Self.data), let m = g.modifiedTime.flatMap(Self.data) else { return nil }
            return FileDrive(id: g.id, nome: g.name, tipo: g.mimeType, byte: g.quotaBytesUsed.flatMap { Int64($0) } ?? 0, impronta: g.sha256Checksum ?? g.md5Checksum, creato: c, modificato: m, visto: g.viewedByMeTime.flatMap(Self.data),
                             mio: g.ownedByMe == true, cestinabile: g.capabilities?.canTrash == true, condiviso: g.shared ?? false, speciale: g.starred ?? false, link: g.webViewLink.flatMap { URL(string: $0) }.flatMap { $0.scheme == "https" ? $0 : nil })
        }, e.nextPageToken)
    }

    private func segna(_ id: String, _ via: Bool) async throws {
        try await cliente.manda(Richiesta(Richiesta.url(Self.base + "/files/" + Richiesta.codifica(id), [("fields", "id")]), metodo: "PATCH", corpo: Data(#"{"trashed":\#(via)}"#.utf8), tipo: "application/json"), costo: 50)
    }
    public func cestina(_ id: String) async throws { try await segna(id, true) }
    public func ripristina(_ id: String) async throws { try await segna(id, false) }

    /// Le date di Google: "2024-03-01T10:20:30.123Z".
    static func data(_ s: String) -> Date? {
        guard let m = s.matches(#"^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)(?:\.\d+)?Z$"#).first?.dropFirst().compactMap({ Int($0) }), m.count == 6 else { return nil }
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c.date(from: DateComponents(year: m[0], month: m[1], day: m[2], hour: m[3], minute: m[4], second: m[5]))
    }
}
