import Photos
import SwiftUI
import Nucleo

enum Immagini {
    static let gestore: PHCachingImageManager = { let g = PHCachingImageManager(); g.allowsCachingHighQualityImages = false; return g }()

    static func opzioni() -> PHImageRequestOptions {
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic; o.resizeMode = .fast; o.isNetworkAccessAllowed = true
        return o
    }

    /// Anche una richiesta che non blocca può fermarsi a leggere la prima miniatura: se il servizio di Foto è occupato
    /// l'interfaccia resterebbe ferma con lui. Si chiede quindi da una coda a parte, poche per volta.
    private static let coda: OperationQueue = { let c = OperationQueue(); c.maxConcurrentOperationCount = 6; c.qualityOfService = .userInteractive; return c }()

    private final class Richiesta: @unchecked Sendable {
        private let l = NSLock(); private var id: PHImageRequestID?, chiusa = false
        var annullata: Bool { l.lock(); defer { l.unlock() }; return chiusa }
        func partita(_ x: PHImageRequestID) { l.lock(); let tardi = chiusa; id = x; l.unlock(); if tardi { gestore.cancelImageRequest(x) } }
        func annulla() { l.lock(); chiusa = true; let x = id; l.unlock(); if let x { gestore.cancelImageRequest(x) } }
    }

    /// Prima una versione veloce, poi quella definitiva, scaricandola da iCloud se serve.
    static func flusso(_ a: PHAsset, pixel: CGSize, riempi: Bool) -> AsyncStream<UIImage> {
        AsyncStream { c in
            let r = Richiesta()
            c.onTermination = { _ in r.annulla() }
            coda.addOperation {
                guard !r.annullata else { return }
                r.partita(gestore.requestImage(for: a, targetSize: pixel, contentMode: riempi ? .aspectFill : .aspectFit, options: opzioni()) { i, info in
                    if let i { c.yield(i) }
                    if !((info?[PHImageResultIsDegradedKey] as? Bool) ?? false) { c.finish() }
                })
            }
        }
    }

    private final class Raccolta: @unchecked Sendable {
        private let l = NSLock(); private var foto: [UIImage] = [], attesa: CheckedContinuation<[UIImage], Never>?
        init(_ c: CheckedContinuation<[UIImage], Never>) { attesa = c }
        var serve: Bool { l.lock(); defer { l.unlock() }; return attesa != nil }
        func aggiungi(_ i: UIImage) { l.lock(); foto.append(i); l.unlock() }
        func consegna() { l.lock(); let c = attesa, f = foto; attesa = nil; l.unlock(); c?.resume(returning: f) }
    }

    /// Miniature subito, da mostrare mentre le foto se ne vanno: dopo l'eliminazione non si possono più chiedere.
    /// Sono un di più: passato il tempo dato si va avanti con quelle arrivate, perché chi elimina aspetta la domanda di iOS, non loro.
    static func miniature(_ a: [PHAsset], lato: CGFloat, entro: Double = 0.5) async -> [UIImage] {
        await withCheckedContinuation { c in
            let r = Raccolta(c)
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + entro) { r.consegna() }
            coda.addOperation {
                let o = PHImageRequestOptions(); o.isSynchronous = true; o.deliveryMode = .fastFormat; o.resizeMode = .fast
                for x in a where r.serve { gestore.requestImage(for: x, targetSize: CGSize(width: lato, height: lato), contentMode: .aspectFill, options: o) { i, _ in if let i { r.aggiungi(i) } } }
                r.consegna()
            }
        }
    }

    /// Immagine intera alla massima qualità, per gli strumenti.
    static func intera(_ a: PHAsset, lato: CGFloat = 4096) async throws -> UIImage {
        let o = PHImageRequestOptions()
        o.deliveryMode = .highQualityFormat; o.resizeMode = .exact; o.isNetworkAccessAllowed = true
        let lunga = CGFloat(max(a.pixelWidth, a.pixelHeight))
        let k = min(1, lato / max(1, lunga))
        let px = CGSize(width: CGFloat(a.pixelWidth) * k, height: CGFloat(a.pixelHeight) * k)
        return try await withCheckedThrowingContinuation { c in
            PHImageManager.default().requestImage(for: a, targetSize: px, contentMode: .aspectFit, options: o) { i, info in
                if let i { c.resume(returning: i) } else { c.resume(throwing: (info?[PHImageErrorKey] as? Error) ?? Guaio("Non riesco ad aprire questa foto.")) }
            }
        }
    }
}

/// Una foto della libreria. Occupa lo spazio che le si dà e, se ritagliata, tiene in vista il soggetto.
struct Foto: View {
    var id: String?
    var riempi = true
    /// Lato massimo in pixel richiesto; di solito basta la dimensione sullo schermo.
    var scala: CGFloat = 1
    @Environment(Libreria.self) private var libreria
    @Environment(\.displayScale) private var densita
    @State private var immagine: UIImage?
    @State private var mostrata: String?

    var body: some View {
        GeometryReader { g in
            ZStack {
                if let immagine {
                    if riempi { ritaglio(immagine, g.size) } else { Image(uiImage: immagine).resizable().scaledToFit().frame(width: g.size.width, height: g.size.height) }
                } else {
                    Rectangle().fill(Color.inchiostro.opacity(0.12))
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .task(id: Chiave(id: id, lato: Int(g.size.width.rounded()), edizione: libreria.contenuto[id ?? ""])) { await carica(g.size) }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private struct Chiave: Equatable { var id: String?; var lato: Int; var edizione: Date? }

    private func ritaglio(_ i: UIImage, _ s: CGSize) -> some View {
        let k = max(s.width / max(1, i.size.width), s.height / max(1, i.size.height))
        let w = i.size.width * k, h = i.size.height * k
        let a = id.flatMap { libreria.analisi($0) }
        let cx = CGFloat(a?.centroX ?? 0.5) * w, cy = CGFloat(a?.centroY ?? 0.5) * h, cima = id.flatMap { libreria.voce($0) }?.tratti.contains(.screenshot) == true
        // Uno screenshot si riconosce dal titolo, che sta in alto. Nelle altre foto il soggetto va al centro, ma l'immagine non deve mai scoprire il fondo.
        let ox = min(0, max(s.width - w, s.width / 2 - cx)), oy = cima ? 0 : min(0, max(s.height - h, s.height / 2 - cy))
        return Image(uiImage: i).resizable().frame(width: w, height: h).offset(x: ox - (s.width - w) / 2, y: oy - (s.height - h) / 2)
    }

    private func carica(_ s: CGSize) async {
        guard let id, let a = libreria.asset[id], s.width > 1, s.height > 1 else { if id == nil || mostrata != id { immagine = nil; mostrata = nil }; return }
        if mostrata != id { immagine = nil }
        for await i in Immagini.flusso(a, pixel: CGSize(width: s.width * densita * scala, height: s.height * densita * scala), riempi: riempi) {
            if Task.isCancelled { return }
            immagine = i; mostrata = id
        }
    }
}
