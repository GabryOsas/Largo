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

    var body: some View {
        elenco
            .listStyle(.plain)
            .navigationTitle("File e download").navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .safeAreaBar(edge: .bottom) { piede }
            .fileImporter(isPresented: $scegli, allowedContentTypes: [.folder]) { if case let .success(u) = $0 { stanza.aggiungi(u) } }
            .confirmationDialog("Eliminare \(scelti.count) file?", isPresented: $conferma, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) { stanza.elimina(scelti); scelti = [] }
            } message: { Text(stanza.nomi(scelti) + "\n\nVanno in Eliminati di recente dell'app File. Dove il cestino non esiste, come su una chiavetta, l'eliminazione è definitiva.") }
            .alert(stanza.esito ?? "", isPresented: Binding(get: { stanza.esito != nil }, set: { if !$0 { stanza.esito = nil } })) { Button("OK") {} }
            .quickLookPreview($vista)
            .onDisappear { stanza.chiudi() }
            .task { stanza.riapri() }
    }

    private var elenco: some View {
        List {
            if stanza.cartelle.isEmpty { invito } else {
                Section("Cartelle") {
                    ForEach(stanza.cartelle) { c in
                        LabeledContent { Text(c.letta ? Formati.byte(c.byte) : "") } label: { Label(c.nome, systemImage: "folder") }
                            .swipeActions { Button("Togli", role: .destructive) { stanza.togli(c) } }
                    }
                    Button("Aggiungi cartella", systemImage: "plus") { scegli = true }
                }
                if stanza.lavora { Section { HStack(spacing: 12) { ProgressView(); Text("Leggo \(Formati.numero(stanza.letti)) file").foregroundStyle(.secondary).monospacedDigit() } } }
                trovati
            }
        }
    }

    private var invito: some View {
        ContentUnavailableView {
            Label("Scegli una cartella", systemImage: "folder")
        } description: {
            Text("Largo legge solo le cartelle che gli apri tu. Comincia da Download, in iCloud Drive o in \"Su iPhone\".")
        } actions: { Button("Scegli cartella") { scegli = true }.buttonStyle(.glassProminent).controlSize(.large).accessibilityIdentifier("scegli-cartella") }
            .listRowBackground(Color.clear).listRowSeparator(.hidden).padding(.top, 60)
    }

    @ViewBuilder private var trovati: some View {
        if !stanza.doppi.isEmpty {
            Section {
                ForEach(stanza.doppi, id: \.first?.id) { (g: [Documento]) in
                    ForEach(g) { (d: Documento) in riga(d, nota: d.id == g.first?.id ? "Originale" : "Copia") }
                }
            } header: { testata("Doppi", stanza.doppi.flatMap { Array($0.dropFirst()) }) }
        }
        if !stanza.grandi.isEmpty { Section { ForEach(stanza.grandi) { riga($0) } } header: { testata("Più grandi", nil) } }
        if !stanza.vecchi.isEmpty { Section { ForEach(stanza.vecchi) { riga($0) } } header: { testata("Fermi da più di un anno", stanza.vecchi) } }
        if !stanza.lavora, stanza.doppi.isEmpty, stanza.grandi.isEmpty, stanza.vecchi.isEmpty { Text("Qui non c'è niente di grande, vecchio o doppio.").foregroundStyle(.secondary) }
    }

    @ViewBuilder private var piede: some View {
        if !scelti.isEmpty {
            PulsanteGrande("Elimina \(scelti.count) file, \(Formati.byte(stanza.peso(scelti)))", ruolo: .destructive) { conferma = true }.padding(.horizontal, Misure.margine).padding(.vertical, 10).accessibilityIdentifier("file-elimina")
        }
    }

    private func testata(_ t: String, _ tutti: [Documento]?) -> some View {
        HStack {
            Text(t).font(.headline).foregroundStyle(.primary)
            Spacer()
            if let ids = tutti?.map(\.id) { let si = ids.allSatisfy(scelti.contains); Button(si ? "Deseleziona" : "Seleziona") { if si { scelti.subtract(ids) } else { scelti.formUnion(ids) } }.font(.subheadline) }
        }.textCase(nil)
    }

    private func riga(_ d: Documento, nota: String? = nil) -> some View {
        HStack(spacing: 14) {
            Button { if scelti.remove(d.id) == nil { scelti.insert(d.id) } } label: {
                Image(systemName: scelti.contains(d.id) ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(scelti.contains(d.id) ? AnyShapeStyle(Color.accentoScelta) : AnyShapeStyle(.tertiary)).frame(width: 28, height: 36).contentShape(.rect)
            }.accessibilityLabel(scelti.contains(d.id) ? "Selezionato" : "Seleziona").accessibilityIdentifier("scegli-\(d.nome)")
            Button { vista = URL(fileURLWithPath: d.percorso) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.nome).lineLimit(2)
                        Text([nota, d.modificato.giornoCompleto].compactMap { $0 }.joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Formati.byte(d.byte)).font(.subheadline.weight(.medium)).monospacedDigit()
                }.contentShape(.rect)
            }.accessibilityHint("Apre l'anteprima")
        }.buttonStyle(.plain)
    }
}

@MainActor @Observable final class StanzaFile {
    struct Cartella: Identifiable { let id = UUID(); var url: URL, nome: String, segnalibro: Data, byte: Int64 = 0, letta = false }
    private(set) var cartelle: [Cartella] = []
    private(set) var doppi: [[Documento]] = []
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
        // Il selettore di sistema non si può guidare dalle prove: qui si apre una cartella finta dentro l'app.
        if UserDefaults.standard.bool(forKey: "cartellaDiProva") {
            let u = URL.documentsDirectory.appendingPathComponent("Download di prova")
            try? FileManager.default.removeItem(at: u); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            let a = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31 >> 3) }); var b = a; b[299_999] ^= 1
            for (n, d) in [("Bolletta.pdf", a), ("Bolletta copia.pdf", a), ("Quasi uguale.pdf", b)] { try? d.write(to: u.appendingPathComponent(n)) }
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
                        file.append(Documento(percorso: u.path, nome: u.lastPathComponent, byte: Int64(b), modificato: max(v.contentModificationDate ?? .distantPast, v.contentAccessDate ?? .distantPast)))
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
            grandi = Array(e.0.filter { $0.byte >= 20_000_000 && !inDoppi.contains($0.id) }.sorted { $0.byte > $1.byte }.prefix(60))
            let gia = inDoppi.union(grandi.map(\.id))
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

    func elimina(_ ids: Set<String>) {
        var via = 0, byte: Int64 = 0, no = 0
        for id in ids {
            guard let d = tutti[id] else { continue }
            var errore: NSError?, riuscito = false
            NSFileCoordinator().coordinate(writingItemAt: URL(fileURLWithPath: d.percorso), options: .forDeleting, error: &errore) { u in
                // Prima il cestino di File, da cui si può recuperare; dove non esiste, eliminazione diretta.
                riuscito = (try? FileManager.default.trashItem(at: u, resultingItemURL: nil)) != nil || (try? FileManager.default.removeItem(at: u)) != nil
            }
            if riuscito, errore == nil { via += 1; byte += d.byte } else { no += 1 }
        }
        Preferenze.condivise.totali.compressi += byte
        if via > 0 { Vibra.riuscito() }
        esito = "Eliminati \(via) file, \(Formati.byte(byte))." + (no > 0 ? " \(no) non si possono eliminare." : "")
        leggi()
    }
}
