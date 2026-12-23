import CryptoKit
import Photos
import UIKit
import Nucleo

/// Operazioni sulla libreria Foto fuori dal thread principale.
enum Archivista {
    struct Contenuto: Sendable {
        var asset: [String: PHAsset] = [:]
        var voci: [Voce] = []
        /// Data dell'ultimo cambiamento dell'immagine, non dei suoi dati (preferita, album).
        var contenuto: [String: Date] = [:]
        var aggiunta: [String: Date] = [:]
    }

    /// Foto serve una richiesta alla volta e può far aspettare a lungo: le chiamate che bloccano stanno su una coda loro,
    /// mai sul filo dell'interfaccia né sui pochi che Swift divide fra tutti i compiti.
    private static let coda = DispatchQueue(label: "largo.foto", attributes: .concurrent)
    static func aParte<T>(_ q: DispatchQoS = .utility, _ lavoro: @escaping () -> T) async -> T {
        await withCheckedContinuation { c in coda.async(qos: q, flags: .enforceQoS) { c.resume(returning: lavoro()) } }
    }

    /// I file che compongono una foto. Per chi sta guardando lo schermo si chiede con la precedenza.
    static func risorse(_ a: PHAsset, _ q: DispatchQoS = .utility) async -> [PHAssetResource] { await aParte(q) { PHAssetResource.assetResources(for: a) } }

    static func leggi(pesi: [String: Peso]) -> Contenuto {
        let o = PHFetchOptions()
        o.includeAssetSourceTypes = [.typeUserLibrary]
        o.includeAllBurstAssets = true
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let tutti = PHAsset.fetchAssets(with: o)
        var c = Contenuto()
        c.voci.reserveCapacity(tutti.count); c.asset.reserveCapacity(tutti.count)
        tutti.enumerateObjects { a, _, _ in
            guard a.mediaType == .image || a.mediaType == .video else { return }
            let id = a.localIdentifier
            c.asset[id] = a
            c.contenuto[id] = a.adjustmentTimestamp ?? a.creationDate ?? .distantPast
            c.aggiunta[id] = a.addedDate ?? a.creationDate
            c.voci.append(voce(a, pesi[id]))
        }
        return c
    }

    private static func voce(_ a: PHAsset, _ p: Peso?) -> Voce {
        var t: Voce.Tratti = []
        let s = a.mediaSubtypes
        if a.mediaType == .video { t.insert(.video) }
        if s.contains(.photoScreenshot) { t.insert(.screenshot) }
        if s.contains(.videoScreenRecording) { t.insert(.registrazioneSchermo) }
        if s.contains(.photoLive) { t.insert(.live) }
        if s.contains(.photoPanorama) { t.insert(.panorama) }
        if s.contains(.photoDepthEffect) { t.insert(.ritratto) }
        if s.contains(.videoHighFrameRate) { t.insert(.rallenty) }
        if s.contains(.videoTimelapse) { t.insert(.timelapse) }
        if a.isFavorite { t.insert(.preferita) }
        if a.hasAdjustments { t.insert(.modificata) }
        if a.contentType.conforms(to: .rawImage) { t.insert(.raw) }
        if a.burstIdentifier != nil {
            t.insert(.raffica)
            if !a.representsBurst, !a.burstSelectionTypes.contains(.userPick) { t.insert(.interna) }
        }
        if p?.ricevuta == true, t.isDisjoint(with: [.screenshot, .registrazioneSchermo]) { t.insert(.ricevuta) }
        var v = Voce(id: a.localIdentifier, data: a.creationDate, tratti: t, larghezza: a.pixelWidth, altezza: a.pixelHeight, durata: a.duration,
                     latitudine: a.location?.coordinate.latitude, longitudine: a.location?.coordinate.longitude, raffica: a.burstIdentifier, byte: p?.byte)
        v.movimento = p?.movimento ?? 0
        return v
    }

    static func pesa(_ asset: [PHAsset]) async -> [(String, Peso)] { await aParte { asset.compactMap { a in pesa(a).map { (a.localIdentifier, $0) } } } }

    private static func pesa(_ a: PHAsset) -> Peso? {
        let risorse = PHAssetResource.assetResources(for: a)
        guard !risorse.isEmpty else { return nil }
        var tot: Int64 = 0, movimento: Int64 = 0
        for r in risorse {
            guard let n = r.dataSize else { continue }
            tot += Int64(n)
            if r.type == .pairedVideo || r.type == .fullSizePairedVideo || r.type == .adjustmentBasePairedVideo { movimento += Int64(n) }
        }
        guard tot > 0 else { return nil }
        let nome = risorse.first { $0.type == .photo || $0.type == .video }?.originalFilename ?? risorse[0].originalFilename
        return Peso(byte: tot, movimento: movimento, ricevuta: Peso.daFuori(nome: nome) && a.location == nil)
    }

    /// Miniatura già presente sul telefono. Non scarica mai da iCloud.
    static func miniatura(_ a: PHAsset, lato: Int) async -> CGImage? { await aParte { subito(a, lato: lato) } }

    private static func subito(_ a: PHAsset, lato: Int) -> CGImage? {
        for modo in [PHImageRequestOptionsDeliveryMode.highQualityFormat, .fastFormat] {
            let o = PHImageRequestOptions()
            o.isSynchronous = true; o.isNetworkAccessAllowed = false; o.deliveryMode = modo; o.resizeMode = .fast
            nonisolated(unsafe) var esito: CGImage?
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: lato, height: lato), contentMode: .aspectFit, options: o) { i, _ in esito = i.flatMap(diritta) }
            if let esito { return esito }
        }
        return nil
    }

    static func diritta(_ i: UIImage) -> CGImage? {
        if i.imageOrientation == .up, let c = i.cgImage { return c }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: i.size, format: f).image { _ in i.draw(in: CGRect(origin: .zero, size: i.size)) }.cgImage
    }

    /// SHA-256 dell'originale, se è sul telefono. Nil se bisognerebbe scaricarlo.
    static func impronta(_ a: PHAsset) async -> String? {
        let r = await risorse(a)
        guard let principale = r.first(where: { $0.type == .photo || $0.type == .video }) else { return nil }
        let o = PHAssetResourceRequestOptions(); o.isNetworkAccessAllowed = false
        final class Somma: @unchecked Sendable { var h = SHA256() }
        let s = Somma()
        return await withCheckedContinuation { c in
            PHAssetResourceManager.default().requestData(for: principale, options: o, dataReceivedHandler: { s.h.update(data: $0) }, completionHandler: { e in
                c.resume(returning: e == nil ? s.h.finalize().map { String(format: "%02x", $0) }.joined() : nil)
            })
        }
    }

    /// Quota di originali presenti davvero su questo iPhone, da un campione. Con "Ottimizza spazio" molti stanno solo su iCloud.
    static func quotaLocale(_ asset: [PHAsset]) async -> Double? {
        let campione = asset.shuffled().prefix(48)
        guard campione.count >= 8 else { return nil }
        var locali = 0
        for a in campione {
            guard let r = await risorse(a).first(where: { $0.type == .photo || $0.type == .video }) else { continue }
            let o = PHAssetResourceRequestOptions(); o.isNetworkAccessAllowed = false
            final class Stato: @unchecked Sendable { let l = NSLock(); var chiuso = false; var id: PHAssetResourceDataRequestID?
                func chiudi() -> Bool { l.lock(); defer { l.unlock() }; if chiuso { return false }; chiuso = true; return true } }
            let s = Stato()
            let presente: Bool = await withCheckedContinuation { c in
                s.id = PHAssetResourceManager.default().requestData(for: r, options: o, dataReceivedHandler: { _ in if s.chiudi() { c.resume(returning: true) } },
                                                                    completionHandler: { e in if s.chiudi() { c.resume(returning: e == nil) } })
            }
            if let id = s.id { PHAssetResourceManager.default().cancelDataRequest(id) }
            if presente { locali += 1 }
        }
        return Double(locali) / Double(campione.count)
    }

    // MARK: Modifiche

    /// Elimina e, per le copie della stessa immagine, passa preferito e album alla foto che resta.
    static func elimina(_ asset: [PHAsset], eredita: [(da: PHAsset, a: PHAsset)]) async throws {
        let album: [(PHAssetCollection, PHAsset)] = eredita.flatMap { x -> [(PHAssetCollection, PHAsset)] in
            let c = PHAssetCollection.fetchAssetCollectionsContaining(x.da, with: .album, options: nil)
            return (0..<c.count).map { c.object(at: $0) }.filter { $0.canPerform(.addContent) }.map { ($0, x.a) }
        }
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            for x in eredita where x.da.isFavorite && !x.a.isFavorite { PHAssetChangeRequest(for: x.a).isFavorite = true }
            for (c, a) in album { PHAssetCollectionChangeRequest(for: c)?.addAssets([a] as NSArray) }
            PHAssetChangeRequest.deleteAssets(asset as NSArray)
        }
    }

    static func preferita(_ a: PHAsset, _ si: Bool) async throws {
        try await PHPhotoLibrary.shared().performChanges { @Sendable in PHAssetChangeRequest(for: a).isFavorite = si }
    }

    /// Salva un nuovo elemento con la data, il luogo, il preferito e gli album di quello di partenza. Restituisce il nuovo identificatore.
    static func salva(foto: URL? = nil, video: URL? = nil, come a: PHAsset?, sposta: Bool = false) async throws -> String {
        final class Nuovo: @unchecked Sendable { var id: String? }
        let n = Nuovo()
        let album: [PHAssetCollection] = a.map { a in
            let c = PHAssetCollection.fetchAssetCollectionsContaining(a, with: .album, options: nil)
            return (0..<c.count).map { c.object(at: $0) }.filter { $0.canPerform(.addContent) }
        } ?? []
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            let r = PHAssetCreationRequest.forAsset()
            let o = PHAssetResourceCreationOptions(); o.shouldMoveFile = sposta
            if let foto { r.addResource(with: .photo, fileURL: foto, options: o) }
            if let video { r.addResource(with: .video, fileURL: video, options: o) }
            if let a { r.creationDate = a.creationDate; r.location = a.location; r.isFavorite = a.isFavorite }
            n.id = r.placeholderForCreatedAsset?.localIdentifier
            if let p = r.placeholderForCreatedAsset { for c in album { PHAssetCollectionChangeRequest(for: c)?.addAssets([p] as NSArray) } }
        }
        guard let id = n.id else { throw Guaio("Foto non ha confermato il salvataggio.") }
        return id
    }

    /// Mette i file nuovi al posto degli originali in un'unica operazione: o avviene tutto, o non cambia niente.
    /// iOS chiede conferma una volta sola; rispondendo di no non resta nessuna copia.
    static func sostituisci(_ coppie: [(vecchio: PHAsset, nuovo: URL)]) async throws {
        struct Lavoro: @unchecked Sendable { var a: PHAsset, u: URL, album: [PHAssetCollection] }
        let lavori = coppie.map { x -> Lavoro in
            let c = PHAssetCollection.fetchAssetCollectionsContaining(x.vecchio, with: .album, options: nil)
            return Lavoro(a: x.vecchio, u: x.nuovo, album: (0..<c.count).map { c.object(at: $0) }.filter { $0.canPerform(.addContent) })
        }
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            for l in lavori {
                let r = PHAssetCreationRequest.forAsset()
                let o = PHAssetResourceCreationOptions()
                o.originalFilename = PHAssetResource.assetResources(for: l.a).first { $0.type == .photo || $0.type == .video }.map { (($0.originalFilename as NSString).deletingPathExtension as NSString).appendingPathExtension(l.u.pathExtension) ?? $0.originalFilename }
                r.addResource(with: l.a.mediaType == .video ? .video : .photo, fileURL: l.u, options: o)
                r.creationDate = l.a.creationDate; r.location = l.a.location; r.isFavorite = l.a.isFavorite
                if let p = r.placeholderForCreatedAsset { for c in l.album { PHAssetCollectionChangeRequest(for: c)?.addAssets([p] as NSArray) } }
            }
            PHAssetChangeRequest.deleteAssets(lavori.map(\.a) as NSArray)
        }
    }

    static func scarica(_ r: PHAssetResource, in cartella: URL, progresso: (@Sendable (Double) -> Void)? = nil) async throws -> URL {
        let u = cartella.appendingPathComponent(UUID().uuidString + "." + ((r.originalFilename as NSString).pathExtension))
        let o = PHAssetResourceRequestOptions(); o.isNetworkAccessAllowed = true; o.progressHandler = progresso
        try await PHAssetResourceManager.default().writeData(for: r, toFile: u, options: o)
        return u
    }
}

/// Errore con una frase che si può mostrare.
struct Guaio: LocalizedError {
    var frase: String
    init(_ f: String) { frase = f }
    var errorDescription: String? { frase }
}
