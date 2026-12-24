import CryptoKit
import QuickLook
import SwiftUI
import UniformTypeIdentifiers
import Nucleo

/// Le cartelle di File che scegli tu: iOS dà accesso solo a quelle.
struct SchermataFile: View {
    @State private var stanza = StanzaFile()
    @State private var scegli = false
    @State private var scelti = Set<String>()
    @State private var conferma = false
    @State private var vista: URL?
    @Environment(\.dismiss) private var esci

    var body: some View {
        elenco
            .fondo { piede }
            .pagina("File e download", indietro: "Spazio", torna: { esci() }) { if !stanza.cartelle.isEmpty { Comando("Aggiungi") { scegli = true }.accessibilityLabel("Aggiungi cartella") } }
            .fileImporter(isPresented: $scegli, allowedContentTypes: [.folder]) { if case let .success(u) = $0 { stanza.aggiungi(u) } }
            .alert(stanza.esito ?? "", isPresented: Binding(get: { stanza.esito != nil }, set: { if !$0 { stanza.esito = nil } })) { Button("OK") {} }
            .quickLookPreview($vista)
            .onDisappear { stanza.chiudi() }
            .task { stanza.riapri() }
    }

    private var elenco: some View {
        List {
            if stanza.cartelle.isEmpty {
                Libero("I tuoi file", "Largo legge solo le cartelle che gli apri tu. Comincia da Download, in iCloud Drive o in \"Su iPhone\".").padding(.horizontal, -Misure.margine).voceElenco().listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(stanza.cartelle) { c in
                        HStack { Text(c.nome).fontWeight(.semibold); Spacer(); Text(c.letta ? Formati.byte(c.byte) : ""); Comando("Togli") { stanza.togli(c) }.accessibilityLabel("Togli \(c.nome)") }.voceElenco()
                    }
                }
                if stanza.lavora { Text("Leggo \(Formati.numero(stanza.letti)) file").monospacedDigit().voceElenco() }
                trovati
            }
        }.elenco().font(.subheadline)
    }

    @ViewBuilder private var trovati: some View {
        if !stanza.doppi.isEmpty {
            Section {
                ForEach(stanza.doppi, id: \.first?.id) { (g: [Documento]) in
                    ForEach(g) { (d: Documento) in riga(d, nota: d.id == g.first?.id ? "Originale" : "Copia") }
                }
            } header: { testata("Doppi", stanza.doppi.flatMap { Array($0.dropFirst()) }) }
        }
        if !stanza.suICloud.isEmpty { Section { ForEach(stanza.suICloud) { riga($0) } } header: { testata("Al sicuro su iCloud, fermi da tre mesi", stanza.suICloud) } }
        if !stanza.grandi.isEmpty { Section { ForEach(stanza.grandi) { riga($0) } } header: { testata("Più grandi", nil) } }
        if !stanza.vecchi.isEmpty { Section { ForEach(stanza.vecchi) { riga($0) } } header: { testata("Fermi da più di un anno", stanza.vecchi) } }
        if !stanza.lavora, stanza.doppi.isEmpty, stanza.suICloud.isEmpty, stanza.grandi.isEmpty, stanza.vecchi.isEmpty { Text("Qui non c'è niente di grande, vecchio o doppio.").voceElenco() }
    }

    @ViewBuilder private var piede: some View {
        if stanza.cartelle.isEmpty { Lastra("Scegli cartella") { scegli = true }.accessibilityIdentifier("scegli-cartella") } else if !scelti.isEmpty {
            let caricati = stanza.caricati(scelti)
            if caricati { Text("Lasciandoli su iCloud si libera l'iPhone e non perdi niente: si riscaricano aprendoli.").didascalia().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.vertical, 12) }
            HStack(spacing: 0) {
                if caricati { Lastra("Lascia su iCloud") { stanza.lascia(scelti); scelti = [] }.accessibilityIdentifier("file-icloud") }
                Lastra(caricati ? "Elimina" : "Elimina \(scelti.count) file, \(Formati.byte(stanza.peso(scelti)))", ruolo: .destructive) { conferma = true }.accessibilityIdentifier("file-elimina")
            }
                .confirmationDialog("Eliminare \(scelti.count) file?", isPresented: $conferma, titleVisibility: .visible) {
                    Button("Elimina", role: .destructive) { stanza.elimina(scelti); scelti = [] }
                } message: { Text(stanza.nomi(scelti) + "\n\n\(scelti.count == 1 ? "Finisce" : "Finiscono") in Eliminati di recente dell'app File. Dove non c'è, come su una chiavetta, Largo non elimina." + (stanza.daICloud(scelti) ? " I file di iCloud Drive spariscono anche dagli altri tuoi dispositivi." : "")) }
        }
    }

    private func testata(_ t: String, _ tutti: [Documento]?) -> some View {
        HStack {
            Text(t).font(.subheadline.weight(.bold)).foregroundStyle(Color.inchiostro)
            Spacer()
            if let ids = tutti?.map(\.id) { let si = ids.allSatisfy(scelti.contains); Comando(si ? "Deseleziona" : "Seleziona") { if si { scelti.subtract(ids) } else { scelti.formUnion(ids) } } }
        }.padding(.horizontal, Misure.margine).frame(minHeight: Misure.testata).background(Color.carta).listRowInsets(EdgeInsets()).textCase(nil)
    }

    private func riga(_ d: Documento, nota: String? = nil) -> some View {
        RigaDaScegliere(titolo: d.nome, sotto: [nota, d.modificato.giornoCompleto, d.nuvola == .soloLi ? "solo su iCloud" : nil].compactMap { $0 }.joined(separator: ", "), peso: Formati.byte(d.byte), scelta: scelti.contains(d.id), id: d.nome,
                        apri: { vista = URL(fileURLWithPath: d.percorso) }) { if scelti.remove(d.id) == nil { scelti.insert(d.id) } }.voceElenco()
    }
}

/// Una riga di testo da scegliere, per file e messaggi: scelta, si sposta e lascia il posto a "Via", come le foto.
struct RigaDaScegliere: View {
    var titolo: String
    var sotto: String
    var peso: String
    var scelta: Bool
    var id: String
    /// Che cosa si apre toccando il nome; senza, tutta la riga sceglie.
    var apri: (() -> Void)?
    var azione: () -> Void
    @Environment(\.accessibilityReduceMotion) private var fermo

    var body: some View {
        HStack(spacing: 12) {
            Button { apri?() ?? azione() } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(titolo).font(.body.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    Text(sotto).font(.footnote.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }.accessibilityHint(apri == nil ? "" : "Apre l'anteprima")
            Button { withAnimation(fermo ? nil : .gesto) { azione() } } label: {
                HStack(spacing: 10) {
                    Text(peso).monospacedDigit().fontWeight(.medium)
                    if scelta { Parola("Via").fill(Color.via).frame(width: 52, height: 24) } else { Text("Scegli").fontWeight(.semibold).frame(width: 52, alignment: .trailing) }
                }.frame(minHeight: 44).contentShape(.rect)
            }.accessibilityLabel(scelta ? "Selezionato, \(titolo)" : "Seleziona \(titolo)").accessibilityIdentifier("scegli-\(id)")
        }.buttonStyle(.plain).font(.subheadline).foregroundStyle(Color.inchiostro)
    }
}

@MainActor @Observable final class StanzaFile {
    struct Cartella: Identifiable { let id = UUID(); var url: URL, nome: String, segnalibro: Data, byte: Int64 = 0, letta = false }
    private(set) var cartelle: [Cartella] = []
    private(set) var doppi: [[Documento]] = []
    /// Già su iCloud e fermi: basta togliere la copia dall'iPhone.
    private(set) var suICloud: [Documento] = []
    private(set) var grandi: [Documento] = []
    private(set) var vecchi: [Documento] = []
    private(set) var lavora = false
    private(set) var letti = 0
    var esito: String?
    private var tutti: [String: Documento] = [:]
    @ObservationIgnored private var lettura: Task<Void, Never>?
    @ObservationIgnored private var aperte: [URL] = []
    private static let chiave = "cartelle"

    func riapri() {
        guard cartelle.isEmpty else { return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "provaCestino") {
            let casa = URL(fileURLWithPath: NSHomeDirectory()), gruppi = casa.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Shared/AppGroup")
            var posti = [("documenti", URL.documentsDirectory)]
            for g in (try? FileManager.default.contentsOfDirectory(at: gruppi, includingPropertiesForKeys: nil)) ?? [] {
                let f = g.appendingPathComponent("File Provider Storage"); if FileManager.default.fileExists(atPath: f.path) { posti.append(("suIPhone", f)) }
            }
            var r = ["posti \(posti.count)", ((try? FileManager.default.contentsOfDirectory(atPath: gruppi.path)) ?? []).map { g in ((try? FileManager.default.contentsOfDirectory(atPath: gruppi.appendingPathComponent(g).path)) ?? []).joined(separator: ",") }.joined(separator: ";")]
            for (n, p) in posti {
                let c = p.appendingPathComponent("Prova cestino"), u = c.appendingPathComponent("a.txt")
                do { try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true); try Data("a".utf8).write(to: u) } catch { r.append("\(n): non scrive \((error as NSError).code)"); continue }
                var dove: NSURL?
                do { try FileManager.default.trashItem(at: u, resultingItemURL: &dove); r.append("\(n): cestino \(dove?.path?.suffix(90) ?? "?")") } catch { let e = error as NSError; r.append("\(n): \(e.domain) \(e.code) \(e.userInfo[NSUnderlyingErrorKey].map { "\($0)" } ?? "")") }
                try? FileManager.default.removeItem(at: c)
            }
            esito = r.joined(separator: " | "); return
        }
        // Il selettore di sistema non si può guidare dalle prove: qui si apre una cartella finta dentro l'app.
        if UserDefaults.standard.bool(forKey: "cartellaDiProva") {
            let u = URL.documentsDirectory.appendingPathComponent("Download di prova")
            try? FileManager.default.removeItem(at: u); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            let a = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31 >> 3) }); var b = a; b[299_999] ^= 1
            for (n, d) in [("Bolletta.pdf", a), ("Bolletta copia.pdf", a), ("Quasi uguale.pdf", b)] { try? d.write(to: u.appendingPathComponent(n)) }
            try? Data(count: 6_000_000).write(to: u.appendingPathComponent(Self.finto)); try? FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-200 * 86_400)], ofItemAtPath: u.appendingPathComponent(Self.finto).path)
            try? Data(count: 200_000).write(to: u.appendingPathComponent(Self.senzaCestino)); try? FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-700 * 86_400)], ofItemAtPath: u.appendingPathComponent(Self.senzaCestino).path)
            cartelle.append(Cartella(url: u, nome: u.lastPathComponent, segnalibro: Data())); leggi(); return
        }
        #endif
        for b in UserDefaults.standard.array(forKey: Self.chiave) as? [Data] ?? [] {
            var vecchio = false
            guard let u = try? URL(resolvingBookmarkData: b, bookmarkDataIsStale: &vecchio), u.startAccessingSecurityScopedResource() else { continue }
            aperte.append(u)
            cartelle.append(Cartella(url: u, nome: u.lastPathComponent, segnalibro: vecchio ? (try? u.bookmarkData()) ?? b : b))
        }
        salva(); if !cartelle.isEmpty { leggi() }
    }

    func aggiungi(_ u: URL) {
        guard !cartelle.contains(where: { u.standardizedFileURL.path.hasPrefix($0.url.standardizedFileURL.path + "/") || $0.url.standardizedFileURL == u.standardizedFileURL }) else { esito = "Questa cartella c'è già."; return }
        guard u.startAccessingSecurityScopedResource(), let b = try? u.bookmarkData() else { esito = "Non riesco ad aprire questa cartella."; return }
        aperte.append(u); cartelle.append(Cartella(url: u, nome: u.lastPathComponent, segnalibro: b))
        salva(); leggi()
    }

    func togli(_ c: Cartella) { cartelle.removeAll { $0.id == c.id }; c.url.stopAccessingSecurityScopedResource(); aperte.removeAll { $0 == c.url }; salva(); leggi() }
    func chiudi() { lettura?.cancel(); aperte.forEach { $0.stopAccessingSecurityScopedResource() }; aperte = []; cartelle = [] }
    private func salva() { UserDefaults.standard.set(cartelle.map(\.segnalibro), forKey: Self.chiave) }

    #if DEBUG
    /// Il simulatore non ha iCloud: nelle prove questo file si comporta come se fosse già caricato.
    nonisolated private static let finto = "Regata finta.mov"
    nonisolated private static let senzaCestino = "Contratto vecchio.pdf"
    #endif
    /// Dove sta un file, chiesto a iOS.
    nonisolated private static func nuvola(_ u: URL) -> Documento.Nuvola {
        #if DEBUG
        if u.lastPathComponent == finto { return .caricato }
        #endif
        guard let v = try? u.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsUploadedKey, .ubiquitousItemHasUnresolvedConflictsKey]), v.isUbiquitousItem == true else { return .no }
        if v.ubiquitousItemDownloadingStatus == .notDownloaded { return .soloLi }
        return v.ubiquitousItemIsUploaded == true && v.ubiquitousItemHasUnresolvedConflicts != true ? .caricato : .inAttesa
    }
    func caricati(_ ids: Set<String>) -> Bool { !ids.isEmpty && ids.allSatisfy { tutti[$0]?.nuvola == .caricato } }
    func daICloud(_ ids: Set<String>) -> Bool { ids.contains { tutti[$0].map { $0.nuvola != .no } ?? false } }

    func peso(_ ids: Set<String>) -> Int64 { ids.reduce(0) { $0 + (tutti[$1]?.byte ?? 0) } }
    func nomi(_ ids: Set<String>) -> String {
        let n = ids.compactMap { tutti[$0]?.nome }.sorted()
        return n.prefix(6).joined(separator: "\n") + (n.count > 6 ? "\ne altri \(n.count - 6)" : "")
    }

    func leggi() {
        lettura?.cancel(); lavora = true; letti = 0
        let radici = cartelle.map(\.url)
        lettura = Task {
            let conta: @Sendable (Int) -> Void = { n in Task { @MainActor in self.letti = n } }
            let e = await Task.detached(priority: .userInitiated) { () -> ([Documento], [Int64], [[Documento]]) in
                var file: [Documento] = [], pesi: [Int64] = []
                for r in radici {
                    var p: Int64 = 0
                    let chiavi: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .contentAccessDateKey]
                    let giro = FileManager.default.enumerator(at: r, includingPropertiesForKeys: Array(chiavi), options: [.skipsHiddenFiles, .skipsPackageDescendants])
                    while let u = giro?.nextObject() as? URL {
                        if Task.isCancelled { return ([], [], []) }
                        guard let v = try? u.resourceValues(forKeys: chiavi), v.isRegularFile == true, let b = v.fileSize, b > 0 else { continue }
                        file.append(Documento(percorso: u.path, nome: u.lastPathComponent, byte: Int64(b), modificato: max(v.contentModificationDate ?? .distantPast, v.contentAccessDate ?? .distantPast), nuvola: Self.nuvola(u)))
                        p += Int64(b)
                        if file.count % 50 == 0 { conta(file.count) }
                    }
                    pesi.append(p)
                }
                return (file, pesi, Documenti.doppi(file, inizio: { Self.impronta($0, solo: 65_536) }, completa: { Self.impronta($0, solo: nil) }))
            }.value
            guard !Task.isCancelled else { return }
            tutti = Dictionary(e.0.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for i in cartelle.indices where i < e.1.count { cartelle[i].byte = e.1[i]; cartelle[i].letta = true }
            doppi = e.2
            let anno = Date().addingTimeInterval(-365 * 86_400), inDoppi = Set(doppi.flatMap { $0.map(\.id) })
            suICloud = Array(Documenti.daLasciareSuICloud(e.0.filter { !inDoppi.contains($0.id) }, adesso: .now).prefix(200))
            let messi = inDoppi.union(suICloud.map(\.id))
            grandi = Array(e.0.filter { $0.byte >= 20_000_000 && !messi.contains($0.id) }.sorted { $0.byte > $1.byte }.prefix(60))
            let gia = messi.union(grandi.map(\.id))
            vecchi = Array(e.0.filter { $0.modificato < anno && $0.byte >= 100_000 && !gia.contains($0.id) }.sorted { $0.byte > $1.byte }.prefix(200))
            lavora = false
        }
    }

    /// Impronta del file, tutto o solo l'inizio. I file che stanno solo su iCloud non vengono scaricati.
    nonisolated private static func impronta(_ d: Documento, solo: Int?) -> String? {
        let u = URL(fileURLWithPath: d.percorso)
        if let v = try? u.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]), let s = v.ubiquitousItemDownloadingStatus, s == .notDownloaded { return nil }
        guard let f = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? f.close() }
        var h = SHA256()
        if let solo { h.update(data: (try? f.read(upToCount: solo)) ?? Data()) } else {
            while let p = try? f.read(upToCount: 1 << 20), !p.isEmpty { if Task.isCancelled { return nil }; h.update(data: p) }
        }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Toglie la copia dall'iPhone e lascia quella su iCloud. Se nel frattempo il file è cambiato e non è ancora caricato, resta dov'è.
    func lascia(_ ids: Set<String>) {
        var via = 0, byte: Int64 = 0, no = 0
        for id in ids {
            guard let d = tutti[id] else { continue }
            let u = URL(fileURLWithPath: d.percorso)
            guard Self.nuvola(u) == .caricato else { no += 1; continue }
            #if DEBUG
            if d.nome == Self.finto { try? FileManager.default.removeItem(at: u); via += 1; byte += d.byte; continue }
            #endif
            do { try FileManager.default.evictUbiquitousItem(at: u); via += 1; byte += d.byte } catch { no += 1 }
        }
        Preferenze.condivise.totali.compressi += byte
        if via > 0 { Vibra.riuscito() }
        esito = (via > 0 ? "\(via == 1 ? "Un file sta" : "\(via) file stanno") solo su iCloud. Sull'iPhone \(Formati.byte(byte)) in meno." : "") + (no > 0 ? (via > 0 ? " " : "") + "iOS non ha tolto \(no == 1 ? "un file" : "\(no) file"): \(no == 1 ? "è rimasto" : "sono rimasti") dov'\(no == 1 ? "era" : "erano")." : "")
        leggi()
    }

    private static func cestina(_ u: URL) -> Bool {
        if (try? FileManager.default.trashItem(at: u, resultingItemURL: nil)) != nil { return true }
        #if DEBUG
        // La cartella finta sta dentro l'app, dove iOS non offre un cestino: qui lo si imita, tranne che per il file che prova il rifiuto.
        if UserDefaults.standard.bool(forKey: "cartellaDiProva"), u.lastPathComponent != senzaCestino { return (try? FileManager.default.moveItem(at: u, to: .temporaryDirectory.appendingPathComponent(UUID().uuidString))) != nil }
        #endif
        return false
    }

    func elimina(_ ids: Set<String>) {
        var via = 0, byte: Int64 = 0, no = 0
        for id in ids {
            guard let d = tutti[id] else { continue }
            var errore: NSError?, riuscito = false
            NSFileCoordinator().coordinate(writingItemAt: URL(fileURLWithPath: d.percorso), options: .forDeleting, error: &errore) { u in
                // Solo nel cestino di File, da cui si può recuperare. Dove il cestino non esiste non si elimina: su iCloud Drive sparirebbe anche dagli altri dispositivi.
                riuscito = Self.cestina(u)
            }
            if riuscito, errore == nil { via += 1; byte += d.byte } else { no += 1 }
        }
        Preferenze.condivise.totali.compressi += byte
        if via > 0 { Vibra.riuscito() }
        let fatti = via > 0 ? "\(via == 1 ? "Eliminato" : "Eliminati") \(via) file, \(Formati.byte(byte))." : ""
        let rimasti = no == 0 ? "" : "\(no == 1 ? "Un file è rimasto" : "\(no) file sono rimasti") dov'\(no == 1 ? "era" : "erano"): qui iOS non offre un cestino e Largo non elimina per sempre. Puoi farlo tu dall'app File."
        esito = [fatti, rimasti].filter { !$0.isEmpty }.joined(separator: " ")
        leggi()
    }
}
