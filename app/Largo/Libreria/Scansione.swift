import Photos
import SwiftUI
import Nucleo

@MainActor @Observable final class StatoScansione {
    enum Fase: Equatable { case ferma, peso, sguardo, confronto, lettura, finita }
    var fase = Fase.ferma
    var fatte = 0
    var totale = 0
    /// Vale la pena dirlo solo se c'è parecchio da guardare: per una foto nuova la scheda comparirebbe e sparirebbe subito.
    var visibile = false
    var attiva: Bool { fase == .peso || fase == .sguardo || fase == .confronto || fase == .lettura }
    var quota: Double { totale == 0 ? 0 : Double(fatte) / Double(totale) }
}

/// Lavora in sottofondo e riprende da dove si era fermata: prima i pesi, poi lo sguardo di Vision dalle foto più recenti, infine i confronti.
@MainActor final class Scansione {
    private unowned let libreria: Libreria
    private var compito: Task<Void, Never>?
    private var stato: StatoScansione { libreria.scansione }

    init(_ l: Libreria) { libreria = l }

    func avvia() {
        compito?.cancel()
        // Chi aspetta la fine non deve scambiare quella di prima per quella nuova.
        stato.fase = .ferma; stato.visibile = false
        compito = Task(priority: .utility) { [weak self] in await self?.lavora() }
    }

    func ferma() { compito?.cancel(); stato.fase = .ferma; stato.visibile = false }

    private func lavora() async {
        await pesa()
        guard !Task.isCancelled else { return }
        await confrontaCopie()
        await guarda()
        guard !Task.isCancelled else { return }
        await confronta()
        guard !Task.isCancelled else { return }
        await raffina()
        guard !Task.isCancelled else { return }
        await libreria.imparaGusti()
        await legge()
        guard !Task.isCancelled else { return }
        if libreria.quotaLocale == nil {
            let tutti = Array(libreria.asset.values)
            libreria.ricevi(quota: await Task.detached(priority: .utility) { await Archivista.quotaLocale(tutti) }.value)
        }
        guard !Task.isCancelled else { return }
        stato.fase = .finita; stato.visibile = false
    }

    private func comincia(_ f: StatoScansione.Fase, _ quante: Int) {
        stato.fase = f; stato.totale = quante; stato.fatte = 0
        if quante > 12 { stato.visibile = true }
    }

    private func pesa() async {
        let noti = libreria.archivio.pesi
        let mancanti = libreria.tutte.filter { noti[$0.id] == nil }.compactMap { libreria.asset[$0.id] }
        guard !mancanti.isEmpty else { return }
        comincia(.peso, mancanti.count)
        // Foto risponde a una richiesta per volta: lavorare in parallelo non accelera, e i blocchi piccoli lasciano passare chi sta usando l'app.
        var pronti: [(String, Peso)] = []
        defer { if !pronti.isEmpty { libreria.ricevi(pesi: pronti) } }
        for blocco in mancanti.pezzi(20) {
            if Task.isCancelled { return }
            await respira()
            pronti += await Archivista.pesa(blocco)
            stato.fatte += blocco.count
            if pronti.count >= 200 { libreria.ricevi(pesi: pronti); pronti = [] }
        }
    }

    private func guarda() async {
        let note = libreria.archivio.analisi
        // Dei video si guarda il fotogramma di copertina: serve per scegliere le immagini migliori, non per i doppioni.
        let mancanti = libreria.tutte.filter { note[$0.id] == nil }.compactMap { v in libreria.asset[v.id].map { ($0, libreria.contenuto[v.id] ?? .distantPast) } }
        guard !mancanti.isEmpty else { return }
        comincia(.sguardo, mancanti.count)
        var dallUltimo = 0
        for blocco in mancanti.pezzi(24) {
            if Task.isCancelled { return }
            await respira()
            let nuove = await withTaskGroup(of: [(String, Analisi)].self) { g in
                for parte in blocco.pezzi(8) {
                    g.addTask(priority: .utility) {
                        var x: [(String, Analisi)] = []
                        for (a, quando) in parte where !Task.isCancelled {
                            await self.cedi()
                            if let cg = await Archivista.miniatura(a, lato: Occhio.latoMiniatura) { x.append((a.localIdentifier, await Occhio.guarda(cg, contenuto: quando))) }
                        }
                        return x
                    }
                }
                return await g.reduce(into: []) { $0 += $1 }
            }
            libreria.ricevi(analisi: nuove)
            stato.fatte += blocco.count; dallUltimo += blocco.count
            // Con una libreria grande i primi gruppi compaiono senza aspettare la fine.
            if dallUltimo >= 1_800 { dallUltimo = 0; await confronta(finale: false) }
        }
    }

    private func confronta(finale: Bool = true) async {
        if finale { stato.fase = .confronto; stato.totale = 0 }
        let voci = libreria.tutte, analisi = libreria.archivio.analisi, severita = Preferenze.condivise.severita
        let asset = libreria.asset, mappa = Dictionary(voci.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let schermo: @Sendable (String) -> Bool = { !(mappa[$0]?.tratti.isDisjoint(with: [.screenshot, .registrazioneSchermo]) ?? true) }
        let lavoro = Task.detached(priority: .utility) { () -> [Gruppo] in
            let g = Simili.gruppi(voci, analisi, severita: severita, annullato: { Task.isCancelled })
            return await Simili.verifica(g, pagina: { schermo($0) || analisi[$0]?.servizio == true }, schermata: schermo) { id in
                guard !Task.isCancelled, let a = asset[id], let cg = await Archivista.miniatura(a, lato: Occhio.latoGrande) else { return nil }
                return Occhio.griglia(cg)
            }
        }
        let g = await withTaskCancellationHandler { await lavoro.value } onCancel: { lavoro.cancel() }
        if !Task.isCancelled { libreria.ricevi(gruppi: g) }
    }

    private func confrontaCopie() async {
        let pesi = libreria.archivio.pesi
        let voci = libreria.tutte.map { v in var x = v; x.byte = pesi[v.id]?.byte; return x }
        var gruppi: [Gruppo] = []
        for g in Copie.candidate(voci) {
            if Task.isCancelled { return }
            var perImpronta: [String: [Voce]] = [:], nuove: [(String, String)] = []
            for v in g {
                var h = libreria.archivio.impronteFile[v.id]
                if h == nil, let a = libreria.asset[v.id] {
                    h = await Task.detached(priority: .utility) { await Archivista.impronta(a) }.value
                    if let h { nuove.append((v.id, h)) }
                }
                if let h { perImpronta[h, default: []].append(v) }
            }
            libreria.archivio.salvaImpronteFile(nuove)
            gruppi += perImpronta.values.filter { $0.count > 1 }.map(Copie.gruppo)
        }
        libreria.ricevi(copie: gruppi)
    }

    /// Il testo degli screenshot, per capire quali non servono più: codici usati, biglietti passati, offerte finite.
    private func legge() async {
        let note = libreria.archivio.contenuti, cal = libreria.calendario
        let fila = libreria.tutte.filter { note[$0.id] == nil && $0.tratti.contains(.screenshot) }.compactMap { v in libreria.asset[v.id].map { ($0, v) } }
        guard !fila.isEmpty else { return }
        comincia(.lettura, fila.count)
        for blocco in fila.pezzi(24) {
            if Task.isCancelled { return }
            await respira()
            let nuovi = await withTaskGroup(of: [(String, Nucleo.Contenuto)].self) { g in
                for parte in blocco.pezzi(8) {
                    g.addTask(priority: .utility) {
                        var x: [(String, Nucleo.Contenuto)] = []
                        for (a, v) in parte where !Task.isCancelled { await self.cedi(); if let c = await Occhio.leggi(a, v, calendario: cal) { x.append((v.id, c)) } }
                        return x
                    }
                }
                return await g.reduce(into: []) { $0 += $1 }
            }
            libreria.ricevi(contenuti: nuovi)
            stato.fatte += blocco.count
        }
    }

    /// Le foto in gara si riguardano da vicino, poi si sceglie di nuovo la migliore.
    private func raffina() async {
        let analisi = libreria.archivio.analisi
        let ids = libreria.gruppi.filter { !$0.stessaImmagine }.flatMap(\.voci).filter { analisi[$0]?.raffinata == false }
        guard !ids.isEmpty else { return }
        for blocco in ids.compactMap({ id in libreria.asset[id].map { ($0, analisi[id]!) } }).pezzi(12) {
            if Task.isCancelled { return }
            await respira()
            let nuove = await withTaskGroup(of: [(String, Analisi)].self) { g in
                for parte in blocco.pezzi(6) {
                    g.addTask(priority: .utility) {
                        var x: [(String, Analisi)] = []
                        for (a, prima) in parte where !Task.isCancelled { await self.cedi(); if let cg = await Archivista.miniatura(a, lato: Occhio.latoGrande) { x.append((a.localIdentifier, await Occhio.raffina(prima, cg))) } }
                        return x
                    }
                }
                return await g.reduce(into: []) { $0 += $1 }
            }
            libreria.ricevi(analisi: nuove)
        }
        await confronta()
    }

    /// Chi comprime, taglia o elimina ha la precedenza. Si guarda a ogni foto: un blocco intero toglierebbe il processore al lavoro che stai aspettando.
    private func cedi() async { while libreria.precedenze > 0, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) } }

    /// Lascia passare i lavori che stai aspettando. Se il telefono scalda o è in risparmio energetico, rallenta.
    private func respira() async {
        let p = ProcessInfo.processInfo
        await cedi()
        while p.thermalState == .critical, !Task.isCancelled { try? await Task.sleep(for: .seconds(5)) }
        if p.thermalState == .serious { try? await Task.sleep(for: .seconds(1)) } else if p.isLowPowerModeEnabled { try? await Task.sleep(for: .milliseconds(250)) }
    }
}

extension Array {
    func pezzi(_ n: Int) -> [[Element]] { stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) } }
}
