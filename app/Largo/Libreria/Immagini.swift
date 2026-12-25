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

    /// Una versione arrivata da Foto. `provvisoria`: è quella sfocata che precede quella buona.
    struct Arrivo: Sendable { var immagine: UIImage, nitidezza: Nitidezza }

    /// Prima una versione veloce, poi quella definitiva, scaricandola da iCloud se serve.
    static func flusso(_ a: PHAsset, pixel: CGSize, riempi: Bool) -> AsyncStream<Arrivo> {
        AsyncStream { c in
            let r = Richiesta()
            c.onTermination = { _ in r.annulla() }
            coda.addOperation {
                guard !r.annullata else { return }
                r.partita(gestore.requestImage(for: a, targetSize: pixel, contentMode: riempi ? .aspectFill : .aspectFit, options: opzioni()) { i, info in
                    let provvisoria = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                    if let i { c.yield(Arrivo(immagine: i, nitidezza: Nitidezza(pixel: Int(i.size.width * i.scale * i.size.height * i.scale), provvisoria: provvisoria))) }
                    if !provvisoria { c.finish() }
                })
            }
        }
    }

    /// Le ultime foto mostrate. Una vista che nasce di nuovo, come una riga che torna scorrendo o la foto dopo nel mazzo, parte da qui e non da un riquadro vuoto.
    final class Ricordo { let arrivo: Arrivo, edizione: Date?; init(_ a: Arrivo, _ e: Date?) { arrivo = a; edizione = e } }
    nonisolated(unsafe) private static let memoria: NSCache<NSString, Ricordo> = { let c = NSCache<NSString, Ricordo>(); c.totalCostLimit = 72_000_000; return c }()
    static func ricorda(_ id: String) -> Ricordo? { memoria.object(forKey: id as NSString) }
    static func tieni(_ id: String, _ r: Ricordo) {
        if let gia = ricorda(id), gia.edizione == r.edizione, !r.arrivo.nitidezza.batte(gia.arrivo.nitidezza) { return }
        memoria.setObject(r, forKey: id as NSString, cost: r.arrivo.nitidezza.pixel * 4)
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
    /// Per la foto che si sta guardando: se tarda ad arrivare, si dice perché.
    var racconta = false
    @Environment(Libreria.self) private var libreria
    @Environment(\.displayScale) private var densita
    @Environment(\.scenePhase) private var fase
    @State private var vista: (id: String, ricordo: Immagini.Ricordo)?
    @State private var avviso: String?

    /// Quella caricata qui, oppure l'ultima vista altrove: si comincia da lì invece che da un riquadro vuoto.
    private var ricordo: Immagini.Ricordo? { id.flatMap { x in vista?.id == x ? vista?.ricordo : Immagini.ricorda(x) } }

    var body: some View {
        GeometryReader { g in
            ZStack {
                if let immagine = ricordo?.arrivo.immagine {
                    if riempi { ritaglio(immagine, g.size) } else { Image(uiImage: immagine).resizable().scaledToFit().frame(width: g.size.width, height: g.size.height) }
                } else {
                    Rectangle().fill(Color.inchiostro.opacity(0.12))
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .overlay(alignment: .bottom) { if racconta, let avviso { Targa(avviso).padding(14).transition(.opacity) } }
            // Tornando nell'app dopo un po' le richieste lasciate a metà sono cadute: si rifanno da sole.
            .task(id: Chiave(id: id, lato: Int(g.size.width.rounded()), edizione: libreria.contenuto[id ?? ""], dietro: fase == .background)) { await carica(g.size) }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private struct Chiave: Equatable { var id: String?; var lato: Int; var edizione: Date?; var dietro: Bool }

    private func ritaglio(_ i: UIImage, _ s: CGSize) -> some View {
        let k = max(s.width / max(1, i.size.width), s.height / max(1, i.size.height))
        let w = i.size.width * k, h = i.size.height * k
        let a = id.flatMap { libreria.analisi($0) }
        let cx = CGFloat(a?.centroX ?? 0.5) * w, cy = CGFloat(a?.centroY ?? 0.5) * h, cima = id.flatMap { libreria.voce($0) }?.tratti.contains(.screenshot) == true
        // Uno screenshot si riconosce dal titolo, che sta in alto. Nelle altre foto il soggetto va al centro, ma l'immagine non deve mai scoprire il fondo.
        let ox = min(0, max(s.width - w, s.width / 2 - cx)), oy = cima ? 0 : min(0, max(s.height - h, s.height / 2 - cy))
        return Image(uiImage: i).resizable().frame(width: w, height: h).offset(x: ox - (s.width - w) / 2, y: oy - (s.height - h) / 2)
    }

    /// Sullo schermo si cambia solo in meglio: la versione sfocata vale finché non c'è niente, e una misura più piccola non si chiede.
    private func carica(_ s: CGSize) async {
        guard let id, let a = libreria.asset[id], s.width > 1, s.height > 1 else { return }
        let edizione = libreria.contenuto[id], k = densita * scala, r = CGFloat(max(1, a.pixelWidth)) / CGFloat(max(1, a.pixelHeight))
        let w = riempi ? max(s.width, s.height * r) : min(s.width, s.height * r), servono = min(a.pixelWidth * a.pixelHeight, Int(w * k * w / r * k))
        if let gia = ricordo { vista = (id, gia); if gia.edizione == edizione, gia.arrivo.nitidezza.basta(per: servono) { return } }
        let lenta = racconta ? Task { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { withAnimation(.quieta) { avviso = "La scarico da iCloud" } } } : nil
        defer { lenta?.cancel(); if avviso != nil { avviso = nil } }
        var pausa = 1.0
        while !Task.isCancelled {
            var arrivata = false
            for await n in Immagini.flusso(a, pixel: CGSize(width: s.width * k, height: s.height * k), riempi: riempi) {
                if Task.isCancelled { return }
                arrivata = arrivata || !n.nitidezza.provvisoria
                let ora = vista?.id == id ? vista?.ricordo : nil
                guard n.nitidezza.batte(ora?.arrivo.nitidezza, ritoccata: ora.map { $0.edizione != edizione } ?? false) else { continue }
                let nuovo = Immagini.Ricordo(n, edizione); vista = (id, nuovo)
                if !n.nitidezza.provvisoria { Immagini.tieni(id, nuovo) }
            }
            if arrivata || Task.isCancelled { return }
            // La richiesta è finita senza la foto buona: rete assente, iCloud occupato, collegamento con Foto caduto. Finché la foto è sullo schermo si riprova.
            if racconta { lenta?.cancel(); withAnimation(.quieta) { avviso = "iCloud non risponde, riprovo" } }
            try? await Task.sleep(for: .seconds(pausa)); pausa = min(20, pausa * 2)
        }
    }
}
