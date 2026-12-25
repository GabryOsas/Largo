import Photos
import SwiftUI
import Nucleo

struct Album: Identifiable, Hashable {
    let id: String
    var titolo: String
    var quante: Int
    var copertina: String?
    var sistema: Bool
}

/// Lo stato dell'app: cosa c'è nella libreria, cosa hai deciso e cosa ha capito l'analisi.
@MainActor @Observable final class Libreria: NSObject {
    enum Permesso { case daChiedere, completo, limitato, negato }

    private(set) var permesso = Permesso.daChiedere
    private(set) var pronta = false
    /// Tutto ciò che si può sfogliare, dal più recente.
    private(set) var voci: [Voce] = []
    private(set) var mappa: [String: Voce] = [:]
    private(set) var fasce: [Fascia] = []
    private(set) var album: [Album] = []
    private(set) var giorno: [(anno: Int, voci: [Voce])] = []
    /// Giorni dell'anno in cui c'è qualcosa da ricordare: quelli vuoti non interrompono la serie.
    private(set) var giorniPieni: Set<Int> = []
    private(set) var recenti: [String] = []
    private(set) var inventario = Inventario()
    private(set) var cestino: [String] = []
    private(set) var dopo: [String] = []
    /// Cresce a ogni scelta. L'archivio delle decisioni non avvisa le schermate: lo fa questo, letto da `scelta`.
    private var scelteFatte = 0
    private(set) var gusti: Gusti?
    /// La strada più corta per liberare spazio, rifatta a ogni cambiamento.
    private(set) var piano = Piano()
    var traguardi: [Int64] {
        #if DEBUG
        // Le foto di prova pesano poco: per provare un traguardo ne serve uno alla loro portata.
        if UserDefaults.standard.bool(forKey: "traguardoDiProva") { return [4_000_000] + piano.traguardi }
        #endif
        return piano.traguardi
    }
    private(set) var byteLibreria: Int64 = 0
    private(set) var pesiPronti = false
    /// Quota degli originali presente sul telefono, se diversa da tutto.
    private(set) var quotaLocale: Double?
    let scansione = StatoScansione()
    /// Cresce a ogni cambiamento della libreria: chi mostra immagini sa di doverle ricaricare.
    private(set) var edizione = 0

    @ObservationIgnored let decisioni: ArchivioDecisioni
    @ObservationIgnored let archivio: ArchivioAnalisi
    @ObservationIgnored private(set) var asset: [String: PHAsset] = [:]
    @ObservationIgnored private(set) var contenuto: [String: Date] = [:]
    @ObservationIgnored private var aggiunta: [String: Date] = [:]
    @ObservationIgnored private(set) var tutte: [Voce] = []
    @ObservationIgnored var gruppi: [Gruppo] = []
    @ObservationIgnored var copie: [Gruppo] = []
    /// Quanto è probabile che tu elimini ogni foto, secondo le tue scelte passate.
    @ObservationIgnored private var previsioni: [String: Double] = [:]
    @ObservationIgnored private var ricalcolo: Task<Void, Never>?
    @ObservationIgnored private var inAttesa = false
    /// Numero dell'ultimo ricalcolo partito e di quello mostrato: uno vecchio finito tardi non copre uno nuovo.
    @ObservationIgnored private var partito = 0
    @ObservationIgnored private var mostrato = 0
    @ObservationIgnored private var rilettura: Task<Void, Never>?
    @ObservationIgnored private var osservo = false
    @ObservationIgnored private lazy var lavoro = Scansione(self)
    /// Lavori pesanti che stai aspettando sullo schermo (una compressione): intanto l'analisi si ferma e lascia a loro il processore.
    @ObservationIgnored var precedenze = 0
    @ObservationIgnored let calendario: Calendar = { var c = Calendar(identifier: .gregorian); c.locale = Locale(identifier: "it_IT"); return c }()

    override init() {
        let casa = URL.applicationSupportDirectory.appendingPathComponent("Largo")
        #if DEBUG
        // Le prove automatiche ripartono ogni volta da zero.
        if UserDefaults.standard.bool(forKey: "daCapo") {
            // L'analisi si conserva, tranne quando è proprio lei da provare.
            for f in ["decisioni.lrg", "gusti.lrg", "mazzo.json"] + (UserDefaults.standard.bool(forKey: "senzaAnalisi") ? ["analisi.lrg"] : []) { try? FileManager.default.removeItem(at: casa.appendingPathComponent(f)) }
            if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        }
        #endif
        decisioni = ArchivioDecisioni(url: casa.appendingPathComponent("decisioni.lrg"))
        archivio = ArchivioAnalisi(url: casa.appendingPathComponent("analisi.lrg"))
        super.init()
        aggiornaPermesso()
    }

    // MARK: Permesso e lettura

    func aggiornaPermesso() {
        permesso = switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized: .completo
        case .limited: .limitato
        case .denied, .restricted: .negato
        default: .daChiedere
        }
    }

    func chiediPermesso() async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        aggiornaPermesso()
        await apri()
    }

    func apri() async {
        guard permesso == .completo || permesso == .limitato else { return }
        if !osservo { PHPhotoLibrary.shared().register(self as PHPhotoLibraryChangeObserver); osservo = true }
        await rileggi()
    }

    private func rileggi() async {
        #if DEBUG
        // Per guardare la casa mentre carica, le prove tengono ferma la lettura finché esiste questo file.
        if !pronta, UserDefaults.standard.bool(forKey: "caricaLento") { while FileManager.default.fileExists(atPath: "/tmp/largo-attesa") { try? await Task.sleep(for: .milliseconds(100)) } }
        #endif
        let pesi = archivio.pesi
        var c = await Task.detached(priority: .userInitiated) { Archivista.leggi(pesi: pesi) }.value
        // Una libreria piena che di colpo risulta vuota vuol dire che Foto non sta rispondendo, non che le foto siano sparite: si aspetta prima di dimenticare le scelte.
        for _ in 0..<5 where c.voci.isEmpty && tutte.count > 20 {
            try? await Task.sleep(for: .seconds(2)); guard !Task.isCancelled else { return }
            c = await Task.detached(priority: .userInitiated) { Archivista.leggi(pesi: pesi) }.value
        }
        // Una foto modificata in Foto va pesata e guardata di nuovo.
        let cambiate = Set(c.contenuto.filter { id, d in archivio.analisi[id].map { abs($0.modifica.timeIntervalSince(d)) > 1 } ?? false }.keys)
        if !cambiate.isEmpty { archivio.dimentica(cambiate) }
        if !tutte.isEmpty || !c.voci.isEmpty {
            // Ciò che è sparito da Foto non deve restare fra le cose da eliminare.
            let sparite = Set(decisioni.cestino + decisioni.dopo).filter { c.asset[$0] == nil }
            if !sparite.isEmpty { decisioni.dimentica(sparite); scelteFatte += 1 }
        }
        // iCloud avvisa di continuo anche quando le foto sono le stesse: in quel caso l'analisi va avanti, senza ripartire ogni volta.
        let stesse = cambiate.isEmpty && c.asset.count == asset.count && c.asset.keys.allSatisfy { asset[$0] != nil }
        asset = c.asset; contenuto = c.contenuto; aggiunta = c.aggiunta; tutte = c.voci
        edizione += 1
        // Insieme, così la casa compare tutta in una volta.
        async let albumLetti: Void = leggiAlbum()
        await ricalcola()
        await albumLetti
        pronta = true
        if !stesse || scansione.fase == .ferma { lavoro.avvia() }
    }

    private func leggiAlbum() async {
        album = await Task.detached(priority: pronta ? .utility : .userInitiated) { () -> [Album] in
            var esito: [Album] = []
            #if DEBUG
            // Nel simulatore non ci sono album: per guardare la loro schermata se ne creano quattro.
            if UserDefaults.standard.bool(forKey: "albumDiProva"), PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).count < 4 {
                try? await PHPhotoLibrary.shared().performChanges {
                    let f = PHAsset.fetchAssets(with: .image, options: nil)
                    for (i, n) in ["Mare 2024", "Lavoro", "Compleanno di nonna Teresa", "Ricette"].enumerated() {
                        PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: n).addAssets((0..<(i + 1) * 5).map { $0 * 4 + i }.filter { $0 < f.count }.map { f.object(at: $0) } as NSArray)
                    }
                }
            }
            #endif
            let miei = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
            let tipi: [PHAssetCollectionSubtype] = [.smartAlbumFavorites, .smartAlbumSelfPortraits, .smartAlbumDepthEffect, .smartAlbumPanoramas, .smartAlbumSlomoVideos, .smartAlbumTimelapses, .smartAlbumCinematic, .smartAlbumRAW, .smartAlbumLongExposures]
            var tutti: [(PHAssetCollection, Bool)] = (0..<miei.count).map { (miei.object(at: $0), false) }
            for t in tipi { if let c = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: t, options: nil).firstObject { tutti.append((c, true)) } }
            for (c, sistema) in tutti {
                let o = PHFetchOptions(); o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
                let f = PHAsset.fetchAssets(in: c, options: o)
                guard f.count > 0 else { continue }
                esito.append(Album(id: c.localIdentifier, titolo: c.localizedTitle ?? "Album", quante: f.count, copertina: f.firstObject?.localIdentifier, sistema: sistema))
            }
            return esito
        }.value
    }

    func voci(album id: String) async -> [String] {
        let ids = await Task.detached { () -> [String] in
            guard let c = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject else { return [] }
            var x: [String] = []
            PHAsset.fetchAssets(in: c, options: nil).enumerateObjects { a, _, _ in x.append(a.localIdentifier) }
            return x
        }.value
        return ids.filter { mappa[$0] != nil }
    }

    // MARK: Calcoli

    /// Rifà fasce, categorie e totali. Le richieste ravvicinate diventano una sola.
    /// L'analisi manda risultati di continuo e passa `calma`: se un ricalcolo è già in programma non lo rimanda, altrimenti non arriverebbe mai.
    func programmaRicalcolo(dopo attesa: Duration = .milliseconds(200), calma: Bool = false) {
        if calma, inAttesa { return }
        ricalcolo?.cancel(); inAttesa = true
        ricalcolo = Task { [weak self] in
            try? await Task.sleep(for: attesa)
            guard !Task.isCancelled else { return }
            self?.inAttesa = false
            await self?.ricalcola()
        }
    }

    private func ricalcola() async {
        partito += 1
        let numero = partito
        let pesi = archivio.pesi, analisi = archivio.analisi, scelte = decisioni.scelte, cal = calendario
        let base = tutte, simili = gruppi, copie = copie, aggiunta = aggiunta, soglia = gusti?.soglia ?? 2, previsioni = previsioni, contenuti = archivio.contenuti
        let oggi = Date()
        struct Esito: Sendable {
            var voci: [Voce], mappa: [String: Voce], fasce: [Fascia], inventario: Inventario, recenti: [String], byte: Int64, pesate: Bool, giorno: [(anno: Int, voci: [Voce])], pieni: Set<Int>, piano: Piano
        }
        let e = await Task.detached(priority: .userInitiated) { () -> Esito in
            let intere = base.map { v -> Voce in
                guard let p = pesi[v.id] else { return v }
                var x = v; x.byte = p.byte; x.movimento = p.movimento
                if p.ricevuta, v.tratti.isDisjoint(with: [.screenshot, .registrazioneSchermo]) { x.tratti.insert(.ricevuta) }
                return x
            }
            let mappa = Dictionary(intere.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let vive = intere.filter { !$0.tratti.contains(.interna) }
            func scelta(_ id: String) -> Scelta { scelte[id]?.scelta ?? .nessuna }
            let inizio = oggi.addingTimeInterval(-30 * 86_400)
            let recenti = vive.filter { scelta($0.id) == .nessuna && (aggiunta[$0.id] ?? .distantPast) > inizio }
                .sorted { (aggiunta[$0.id]!, $0.id) > (aggiunta[$1.id]!, $1.id) }.map(\.id)
            let proposte = vive.compactMap { v in previsioni[v.id].flatMap { $0 >= soglia && !v.protetta && scelta(v.id) == .nessuna ? (v.id, $0) : nil } }.sorted { ($0.1, $0.0) > ($1.1, $1.0) }.prefix(300).map(\.0)
            let inventario = Inventario(voci: intere, analisi: analisi, simili: simili, copie: copie, proposte: proposte, scelta: scelta)
            let piano = Piano(inventario, voce: { mappa[$0] }, scelta: scelta, scaduto: { contenuti[$0]?.appunto?.scaduto(oggi) ?? false }, abitudine: previsioni.isEmpty ? nil : { previsioni[$0.id] ?? 0.5 })
            return Esito(voci: vive, mappa: mappa, fasce: Raccolte.fasce(vive, scelte: scelta, analisi: analisi, calendario: cal),
                         inventario: inventario,
                         recenti: recenti, byte: intere.reduce(0) { $0 + $1.peso }, pesate: intere.allSatisfy { $0.byte != nil },
                         giorno: Raccolte.inQuestoGiorno(vive, oggi: oggi, calendario: cal), pieni: Raccolte.giorniPieni(vive, oggi: oggi, calendario: cal),
                         piano: piano)
        }.value
        guard numero > mostrato else { return }
        mostrato = numero
        voci = e.voci; mappa = e.mappa; fasce = e.fasce; inventario = e.inventario; recenti = e.recenti
        byteLibreria = e.byte; pesiPronti = e.pesate; giorno = e.giorno; giorniPieni = e.pieni; piano = e.piano
        sincronizza()
    }

    private func aggiornaScelte() { scelteFatte += 1; sincronizza() }

    private func sincronizza() {
        if cestino != decisioni.cestino { cestino = decisioni.cestino }
        if dopo != decisioni.dopo { dopo = decisioni.dopo }
    }

    func voce(_ id: String) -> Voce? { mappa[id] }
    func analisi(_ id: String) -> Analisi? { archivio.analisi[id] }
    func appunto(_ id: String) -> Appunto? { archivio.contenuti[id]?.appunto }
    /// Screenshot che ha già fatto il suo dovere: codice usato, biglietto passato, offerta finita.
    func scaduto(_ id: String) -> Bool { appunto(id)?.scaduto(Date()) ?? false }

    // MARK: Scelte

    /// Che cosa hai deciso per una foto. Chi la legge in una schermata si ridisegna subito quando cambi idea.
    func scelta(_ id: String) -> Scelta { _ = scelteFatte; return decisioni.scelta(id) }

    /// Le foto di una categoria ancora da rivedere, senza aspettare che si rifacciano i conti di tutta la libreria.
    func daRivedere(_ c: Categoria) -> [String] {
        inventario[c].voci.filter { id in
            guard mappa[id] != nil else { return false }
            let s = scelta(id)
            return s != .elimina && (s != .tieni || c == .video || c == .live)
        }
    }

    /// Copie o scatti simili su cui c'è ancora da scegliere, anche questi aggiornati a ogni tocco.
    func gruppiDaRivedere(_ c: Categoria) -> [Gruppo] {
        _ = inventario
        let g = Inventario.gruppi(simili: gruppi, copie: copie, voce: { mappa[$0] }, analisi: { archivio.analisi[$0] }, scelta: scelta)
        return c == .copie ? g.copie : g.simili
    }

    func decidi(_ s: [(String, Scelta)]) {
        decisioni.decidi(s)
        Preferenze.condivise.totali.viste += s.count
        // Swipe veloci di fila: i conti si rifanno quando ti fermi.
        aggiornaScelte(); programmaRicalcolo(dopo: .milliseconds(500))
    }

    func decidi(_ ids: [String], _ s: Scelta) { decidi(ids.map { ($0, s) }) }

    @discardableResult func annulla() -> [String] {
        let x = decisioni.annulla()
        Preferenze.condivise.totali.viste -= min(x.count, Preferenze.condivise.totali.viste)
        aggiornaScelte(); programmaRicalcolo()
        return x
    }

    /// Cambia una scelta dalle liste, senza toccare la storia dei gesti.
    func correggi(_ ids: [String], _ s: Scelta) { decisioni.correggi(ids, s); aggiornaScelte(); programmaRicalcolo() }

    /// Una foto decisa in un'altra sessione torna da decidere.
    func ripensa(_ ids: [String]) { Preferenze.condivise.totali.viste -= min(ids.count, Preferenze.condivise.totali.viste); correggi(ids, .nessuna) }

    /// Rimette in gioco un mese già finito.
    func riapri(_ ids: [String]) { decisioni.dimentica(Set(ids)); aggiornaScelte(); programmaRicalcolo(dopo: .zero) }

    // MARK: Serie di "In questo giorno"

    private func vuoto(_ g: Date) -> Bool { let c = calendario.dateComponents([.month, .day], from: g); return !giorniPieni.contains(c.month! * 100 + c.day!) }
    var serieAttuale: Int { Preferenze.condivise.serie.attuale(Date(), calendario, vuoto: vuoto) }
    var giornoFatto: Bool { Preferenze.condivise.serie.fattoOggi(Date(), calendario) }
    func completaGiorno() {
        guard !giorno.isEmpty, !giornoFatto else { return }
        var s = Preferenze.condivise.serie
        s.completa(Date(), calendario, vuoto: vuoto)
        Preferenze.condivise.serie = s
        Task { await Promemoria.aggiorna(self) }
    }

    func ricominciaDaCapo() { decisioni.azzera(); gusti = nil; previsioni = [:]; aggiornaScelte(); programmaRicalcolo(dopo: .zero) }

    func peso(_ ids: some Sequence<String>) -> (byte: Int64, esatto: Bool) {
        ids.reduce(into: (Int64(0), true)) { r, id in if let v = mappa[id] { r.0 += v.peso; if v.byte == nil { r.1 = false } } }
    }

    func conta(_ ids: some Sequence<String>) -> (foto: Int, video: Int) {
        ids.reduce(into: (0, 0)) { r, id in if mappa[id]?.video == true { r.1 += 1 } else { r.0 += 1 } }
    }

    // MARK: Eliminazione

    /// I gruppi di cui, eliminando queste foto, non resterebbe niente. Chi è già segnato altrove non conta come rimasto.
    func persi(_ ids: [String], soloCopie: Bool = false) -> [Gruppo] {
        let via = Set(ids), tutti = copie + gruppi
        return Gruppo.senzaSuperstiti(via.union(cestino), soloCopie ? tutti.filter(\.stessaImmagine) : tutti) { asset[$0] != nil }.filter { $0.voci.contains(where: via.contains) }
    }

    /// Vero se fra queste foto ce n'è qualcuna che ha dei doppioni.
    func doppioni(fra ids: [String]) -> Bool {
        let via = Set(ids)
        return (copie + gruppi).contains { g in g.voci.contains(where: via.contains) && g.voci.filter { asset[$0] != nil }.count > 1 }
    }

    struct Pulizia: Equatable, Identifiable { let id = UUID(); var foto: Int, video: Int, byte: Int64, esatto: Bool }

    /// Elimina dopo la conferma di iOS. Restituisce nil se nel messaggio di sistema si sceglie di non farlo.
    func elimina(_ ids: [String]) async throws -> Pulizia? {
        let insieme = Set(ids)
        let da = ids.compactMap { asset[$0] }
        guard !da.isEmpty else { return nil }
        var eredita: [(da: PHAsset, a: PHAsset)] = []
        for g in gruppi + copie where g.stessaImmagine {
            guard let resta = ([g.migliore] + g.voci).first(where: { !insieme.contains($0) && asset[$0] != nil }) else { continue }
            for x in g.voci where insieme.contains(x) { if let p = asset[x], let q = asset[resta] { eredita.append((p, q)) } }
        }
        let (byte, esatto) = peso(ids), n = conta(ids)
        // Mentre si elimina l'analisi aspetta: Foto serve una richiesta per volta e la conferma deve arrivare subito.
        precedenze += 1; defer { precedenze -= 1 }
        do { try await Archivista.elimina(da, eredita: eredita) } catch let e as PHPhotosError where e.code == .userCancelled { return nil }
        imparaDa(insieme)
        decisioni.dimentica(insieme); archivio.dimentica(insieme)
        for id in ids { asset[id] = nil; mappa[id] = nil }
        tutte.removeAll { insieme.contains($0.id) }; voci.removeAll { insieme.contains($0.id) }
        var t = Preferenze.condivise.totali
        t.foto += n.foto; t.video += n.video; t.byte += byte
        Preferenze.condivise.totali = t
        Preferenze.condivise.pulizie += 1
        aggiornaScelte(); programmaRicalcolo(dopo: .zero)
        return Pulizia(foto: n.foto, video: n.video, byte: byte, esatto: esatto)
    }

    // MARK: Quello che impara

    /// Le foto eliminate non esistono più: si conserva solo ciò che serve per imparare.
    @ObservationIgnored private lazy var memoria = MemoriaGusti()

    private func imparaDa(_ eliminate: Set<String>) {
        let scarti = Set(gruppi.flatMap { g in g.voci.filter { $0 != g.migliore } })
        memoria.aggiungi(eliminate.compactMap { id in
            guard let v = mappa[id], let a = archivio.analisi[id] else { return nil }
            return .init(voce: v, analisi: a, eliminata: true, quando: Date(), scarto: scarti.contains(id))
        })
    }

    func imparaGusti() async {
        let tenute = decisioni.scelte.filter { $0.value.scelta == .tieni || $0.value.scelta == .elimina }
        let scarti = Set(gruppi.flatMap { g in g.voci.filter { $0 != g.migliore } })
        let esempi = memoria.esempi + tenute.compactMap { id, d -> Gusti.Esempio? in
            mappa[id].map { .init(voce: $0, analisi: archivio.analisi[id], eliminata: d.scelta == .elimina, quando: d.quando, scarto: scarti.contains(id)) }
        }
        let v = voci.filter { decisioni.scelta($0.id) == .nessuna }, an = archivio.analisi
        let r = await Task.detached(priority: .utility) { () -> (Gusti?, [String: Double]) in let g = Gusti(esempi); return (g, g?.previsioni(v, an) ?? [:]) }.value
        gusti = r.0; previsioni = r.1
        programmaRicalcolo()
    }

    // MARK: Risultati della scansione

    /// Il peso vero di queste, misurato adesso se l'analisi non ci è ancora arrivata: su una stima non si decide se un video tagliato o compresso conviene.
    func pesaSubito(_ ids: [String]) async {
        let mancanti = ids.filter { archivio.pesi[$0] == nil }.compactMap { asset[$0] }
        guard !mancanti.isEmpty else { return }
        let p = await Archivista.pesa(mancanti)
        guard !p.isEmpty else { return }
        for (id, x) in p { mappa[id]?.byte = x.byte }
        archivio.salvaPesi(p); programmaRicalcolo()
    }
    func ricevi(pesi: [(String, Peso)]) { archivio.salvaPesi(pesi); programmaRicalcolo(dopo: .milliseconds(700), calma: true) }
    func ricevi(analisi: [(String, Analisi)]) { archivio.salva(analisi); programmaRicalcolo(dopo: .milliseconds(1_200), calma: true) }
    func ricevi(contenuti: [(String, Nucleo.Contenuto)]) { archivio.salva(contenuti: contenuti); programmaRicalcolo(dopo: .milliseconds(2_500), calma: true) }
    func ricevi(gruppi g: [Gruppo]) { gruppi = g; programmaRicalcolo() }
    func ricevi(copie c: [Gruppo]) { copie = c; programmaRicalcolo() }
    func ricevi(quota: Double?) { quotaLocale = quota }
    func rifaiGruppi() { lavoro.avvia() }
    func fermaAnalisi() { lavoro.ferma() }
    /// Tornando nell'app: se di notte iOS aveva fermato l'analisi, riprende da dov'era.
    func riprendi() { programmaRicalcolo(); if pronta, scansione.fase == .ferma { lavoro.avvia() } }
}

extension Libreria: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Durante un'importazione arrivano molti avvisi di fila: si rilegge una volta sola.
            rilettura?.cancel()
            rilettura = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                await self?.rileggi()
            }
        }
    }
}

/// Caratteristiche delle foto già eliminate (non le immagini), per ricordare che cosa scarti di solito.
final class MemoriaGusti {
    private(set) var esempi: [Gusti.Esempio] = []
    private let registro = Registro(url: URL.applicationSupportDirectory.appendingPathComponent("Largo/gusti.lrg"))

    init() {
        for r in registro.leggi() {
            var l = Lettore(r)
            guard let tratti = l.intero(UInt32.self), let quando = l.double(), let data = l.double(), let durata = l.double(), let byte = l.intero(Int64.self), let bit = l.intero(UInt8.self) else { continue }
            let v = Voce(id: "", data: data == 0 ? nil : Date(timeIntervalSince1970: data), tratti: .init(rawValue: tratti), durata: durata, latitudine: bit & 1 != 0 ? 0 : nil, byte: byte)
            esempi.append(.init(voce: v, analisi: Analisi.leggi(&l), eliminata: true, quando: Date(timeIntervalSince1970: quando), scarto: bit & 2 != 0))
        }
        if esempi.count > 6_000 { esempi.removeFirst(esempi.count - 3_000); try? registro.riscrivi(esempi.map(riga)) }
    }

    func aggiungi(_ n: [Gusti.Esempio]) { esempi += n; try? registro.aggiungi(n.map(riga)) }

    private func riga(_ e: Gusti.Esempio) -> Data {
        var s = Scrittore()
        s.intero(e.voce.tratti.rawValue); s.reale(e.quando.timeIntervalSince1970); s.reale(e.voce.data?.timeIntervalSince1970 ?? 0)
        s.reale(e.voce.durata); s.intero(e.voce.peso); s.intero(UInt8((e.voce.latitudine == nil ? 0 : 1) | (e.scarto ? 2 : 0)))
        e.analisi?.accoda(a: &s)
        return s.dati
    }
}
