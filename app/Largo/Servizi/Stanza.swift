import SwiftUI
import Nucleo

/// Un servizio aperto: che cosa ha trovato, che cosa hai scelto, che cosa è già nel cestino.
@MainActor @Observable final class Stanza {
    enum Fase: Equatable { case ferma, legge, pronta, guasta(String) }
    struct Esito { var quanti: Int, byte: Int64, esatto: Bool, rimasti: Int, ids: [String], iscrizioni: [Mucchio] }

    let servizio: Servizio
    /// Una casella grande si legge in qualche minuto: intanto lo schermo resta acceso, altrimenti iOS ferma l'app.
    private(set) var fase = Fase.ferma { didSet { UIApplication.shared.isIdleTimerDisabled = fase == .legge } }
    private(set) var frase = ""
    private(set) var quota = 0.0
    private(set) var scrutinio = Scrutinio()
    private(set) var spazio: SpazioDrive?
    /// A che punto è lo spostamento nel cestino.
    private(set) var passo: Double?
    @ObservationIgnored private var lettura: Task<Void, Never>?
    @ObservationIgnored private var cassetta: (any Cassetta)?
    @ObservationIgnored private var deposito: (any Deposito)?
    @ObservationIgnored private var spoglio: Spoglio?
    /// Un guaio che passa da solo, come la rete che manca: tornando nell'app si riprova senza aspettare un tocco.
    @ObservationIgnored private var temporaneo = false

    init(_ s: Servizio) { servizio = s }

    // MARK: Quello che è già stato letto

    /// Leggere una casella grande richiede minuti. Il risultato resta su questo iPhone per mezza giornata: se iOS chiude l'app non si ricomincia.
    /// Prima di spostare qualcosa ogni messaggio viene comunque ricontrollato con Gmail.
    private struct Letto: Codable {
        var sezioni: [SezioneMucchi], scelte: [String: Scelta], quando: Date
        static let file = URL.cachesDirectory.appendingPathComponent("posta.json")
        static func leggi() -> Letto? {
            guard let d = try? Data(contentsOf: file), let x = try? JSONDecoder().decode(Letto.self, from: d), Date().timeIntervalSince(x.quando) < 43_200 else { return nil }
            return x
        }
    }
    private var quando = Date()
    static func dimenticaLetto() { try? FileManager.default.removeItem(at: Letto.file) }
    /// Si chiama a lettura finita e uscendo dall'app.
    func conserva() {
        guard servizio == .posta, fase == .pronta, !Google.condiviso.finti else { return }
        let x = Letto(sezioni: scrutinio.sezioni, scelte: scrutinio.scelte, quando: quando)
        Task.detached(priority: .utility) { try? JSONEncoder().encode(x).write(to: Letto.file, options: [.atomic, .completeFileProtectionUnlessOpen]) }
    }
    private func ritrova() -> Bool {
        guard servizio == .posta, !Google.condiviso.finti, let x = Letto.leggi(), let c = Google.condiviso.cassetta() else { return false }
        cassetta = c; spoglio = Spoglio(c, tenuti: indirizziTenuti); quando = x.quando; scrutinio = Scrutinio(sezioni: x.sezioni, scelte: x.scelte); quota = 1; fase = .pronta
        return true
    }
    private var indirizziTenuti: Set<String> { Set(tenuti.compactMap { $0.hasPrefix("mail|") ? nil : $0.split(separator: "|", maxSplits: 1).last.map(String.init) }) }

    // MARK: Quello che tieni

    /// Le cose tenute non tornano la volta dopo. Restano su questo iPhone.
    private var tenuti: Set<String> { get { Set(UserDefaults.standard.stringArray(forKey: "tenuti-" + servizio.rawValue) ?? []) } set { UserDefaults.standard.set(Array(newValue), forKey: "tenuti-" + servizio.rawValue) } }
    static func dimenticaTenuti() { for s in Servizio.allCases { UserDefaults.standard.removeObject(forKey: "tenuti-" + s.rawValue) } }

    func decidi(_ id: String, _ s: Scelta) { scrutinio.decidi(id, s); ricorda(id) }
    @discardableResult func annulla() -> (id: String, era: Scelta)? { guard let u = scrutinio.annulla() else { return nil }; ricorda(u.id); return u }
    private func ricorda(_ id: String) {
        // I codici sono sempre diversi: tenerne alcuni oggi non vuol dire tenere quelli di domani.
        guard id != "codici" else { return }
        if scrutinio.scelta(id) == .tieni { tenuti.insert(id) } else { tenuti.remove(id) }
    }

    // MARK: Leggere

    func apri() { if fase == .ferma, Google.condiviso.collegati.contains(servizio), !ritrova() { leggi() } }
    /// Di nuovo nell'app: se la lettura si era fermata per un guaio passeggero riparte.
    func torna() { if case .guasta = fase, temporaneo { leggi() } }

    func leggi() {
        lettura?.cancel(); temporaneo = false; fase = .legge; quota = 0; frase = servizio == .posta ? "Guardo quanta posta c'è" : "Leggo l'elenco dei file"
        lettura = Task {
            do {
                try await servizio == .posta ? leggiPosta() : leggiDrive()
                guard !Task.isCancelled else { return }
                quando = Date(); fase = .pronta; conserva()
            } catch is CancellationError {} catch {
                guard !Task.isCancelled else { return }
                if error as? Guasto == .accesso { Google.condiviso.scaduto(servizio) }
                temporaneo = (error as? Guasto)?.temporaneo ?? false
                fase = .guasta((error as? Guasto)?.testo ?? error.localizedDescription)
            }
        }
    }

    func chiudi() { lettura?.cancel(); lettura = nil; fase = .ferma; scrutinio = Scrutinio(); cassetta = nil; deposito = nil; spoglio = nil; spazio = nil }

    private func leggiPosta() async throws {
        cassetta = cassetta ?? Google.condiviso.cassetta()
        guard let cassetta else { throw Guasto.accesso }
        let via = tenuti, s = Spoglio(cassetta, tenuti: indirizziTenuti); spoglio = s
        var pubblicita: [Mazzetto] = [], avvisi: [Mazzetto] = [], codici: [Messaggio] = [], pesanti: [Messaggio] = []
        func mostra() { withAnimation(.quieta) { scrutinio.metti(Scrutinio.posta(pubblicita: pubblicita, avvisi: avvisi, codici: codici, pesanti: pesanti.filter { !via.contains("mail|" + $0.id) })) } }
        pubblicita = try await s.mittenti(.pubblicita) { p in await self.punto(p, da: 0, a: 0.6, mostra: true) }
        mostra(); frase = "Cerco i codici scaduti"
        codici = try await s.singoli(.codici) { f, t in await self.avanza(0.6 + 0.1 * Double(f) / Double(max(1, t))) }
        mostra(); frase = "Cerco gli allegati pesanti"
        pesanti = try await s.singoli(.pesanti) { f, t in await self.avanza(0.7 + 0.1 * Double(f) / Double(max(1, t))) }
        mostra()
        avvisi = try await s.mittenti(.avvisi) { p in await self.punto(p, da: 0.8, a: 0.95, mostra: false) }
        mostra(); frase = "Misuro i più pesanti"
        // Il peso dei mucchi più grossi si stima su più messaggi.
        for m in pubblicita.prefix(20) { let n = try await s.affina(m); if let i = pubblicita.firstIndex(where: { $0.id == n.id }) { pubblicita[i] = n } }
        for m in avvisi.prefix(8) { let n = try await s.affina(m); if let i = avvisi.firstIndex(where: { $0.id == n.id }) { avvisi[i] = n } }
        pubblicita.sort(by: Spoglio.prima); avvisi.sort(by: Spoglio.prima); quota = 1; mostra()
    }

    private func avanza(_ q: Double) { quota = q }
    private func punto(_ p: Spoglio.Punto, da: Double, a: Double, mostra: Bool) {
        quota = da + (a - da) * (p.totale == 0 ? 1 : 1 - Double(p.restano) / Double(p.totale))
        frase = p.restano == 0 ? "Metto in ordine" : "Divido la posta per mittente, restano \(servizio.quanti(p.restano))"
        if mostra { scrutinio.metti(Scrutinio.posta(pubblicita: p.trovati, avvisi: [], codici: [], pesanti: [])) }
    }

    private func leggiDrive() async throws {
        deposito = deposito ?? Google.condiviso.deposito()
        guard let deposito else { throw Guasto.accesso }
        spazio = try await deposito.spazio()
        let p = try await Pulizia.leggi(deposito) { n in await self.letti(n) }, via = tenuti
        withAnimation(.quieta) { scrutinio.metti(Scrutinio.drive(p).map { SezioneMucchi($0.titolo, nota: $0.nota, $0.mucchi.filter { !via.contains($0.id) }) }) }
    }
    private func letti(_ n: Int) { frase = "Letti \(servizio.quanti(n))" }

    // MARK: Il cestino

    /// Sposta nel cestino quello che è segnato nel riepilogo. Quello che è già andato resta contato anche se a metà manca la rete.
    func cestina() async throws -> Esito {
        let scelti = scrutinio.scelti
        var e = Esito(quanti: 0, byte: 0, esatto: true, rimasti: 0, ids: [], iscrizioni: []), fatti = Set<String>(), guaio: Error?
        passo = 0; defer { passo = nil }
        for (i, m) in scelti.enumerated() {
            do {
                let ids = try await sposta(m)
                e.ids += ids; e.quanti += ids.count; e.rimasti += m.quanti - ids.count
                e.byte += m.quanti == 0 ? 0 : Int64(Double(m.byte) * Double(ids.count) / Double(m.quanti)); e.esatto = e.esatto && m.esatto
                if m.iscrizione != .nessuna, !ids.isEmpty { e.iscrizioni.append(m) }
                fatti.insert(m.id); passo = Double(i + 1) / Double(scelti.count)
            } catch { guaio = error; break }
        }
        withAnimation(.quieta) { scrutinio.togli(fatti) }
        conserva()
        if let guaio, e.ids.isEmpty { throw guaio }
        return e
    }

    private func sposta(_ m: Mucchio) async throws -> [String] {
        switch m.genere {
        case let .mittente(x): guard let spoglio else { throw Guasto.accesso }; return try await butta(mail: try await spoglio.daCestinare(x))
        case let .codici(x): guard let spoglio else { throw Guasto.accesso }; return try await butta(mail: try await spoglio.daCestinare(x, .codici))
        case let .messaggio(x): guard let spoglio else { throw Guasto.accesso }; return try await butta(mail: try await spoglio.daCestinare([x], .pesanti))
        case let .copie(f): return try await butta(Array(f.dropFirst()))
        case let .file(f): return try await butta([f])
        }
    }
    /// Mille per volta, come accetta Gmail: se a metà manca la rete, le mail già nel cestino restano contate.
    private func butta(mail ids: [String]) async throws -> [String] {
        guard let cassetta else { throw Guasto.accesso }
        var v: [String] = []
        for da in stride(from: 0, to: ids.count, by: 1_000) {
            let x = Array(ids[da..<min(ids.count, da + 1_000)])
            do { try await cassetta.cestina(x); v += x } catch { if v.isEmpty { throw error }; break }
        }
        return v
    }
    private func butta(_ f: [FileDrive]) async throws -> [String] {
        guard let deposito else { throw Guasto.accesso }
        var v: [String] = []
        for x in f {
            do { try await deposito.cestina(x.id); v.append(x.id) } catch Guasto.assente {} catch { if v.isEmpty { throw error }; break }
        }
        return v
    }

    func ripristina(_ e: Esito) async throws {
        if let cassetta { try await cassetta.ripristina(e.ids) } else if let deposito { for i in e.ids { try await deposito.ripristina(i) } }
        leggi()
    }
}
