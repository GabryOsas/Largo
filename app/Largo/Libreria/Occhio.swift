import CoreGraphics
import CoreML
import Photos
import Vision
import Nucleo

/// Guarda una foto con Vision e con le misure sui pixel. Ogni richiesta è indipendente: se una fallisce le altre valgono.
enum Occhio {
    static let latoMiniatura = 448
    static let latoGrande = 1280

    static func guarda(_ cg: CGImage, contenuto: Date) async -> Analisi {
        var a = Analisi(modifica: contenuto)
        if let m = misure(cg, lato: latoMiniatura) {
            a.nitidezza = m.nitidezza; a.luce = m.luce; a.neri = m.neri; a.bianchi = m.bianchi; a.contrasto = m.contrasto; a.firma = m.firma
        }
        a.approssimata = max(cg.width, cg.height) < 300

        #if targetEnvironment(simulator)
        // Nel simulatore Vision dà la stessa impronta a ogni foto (misurato: somiglianza 1,000). Qui la sostituiscono i colori,
        // così le schermate dei gruppi si possono provare. Sull'iPhone questo ramo non esiste.
        a.impronta = improntaFinta(cg)
        #else
        var impronta = GenerateImageFeaturePrintRequest(); prepara(&impronta)
        if let o = try? await impronta.perform(on: cg, orientation: nil) { a.impronta = Impronta(originale: numeri(o)) }
        #endif

        var estetica = CalculateImageAestheticsScoresRequest(); prepara(&estetica)
        if let o = try? await estetica.perform(on: cg, orientation: nil) { a.estetica = o.overallScore; a.servizio = o.isUtility }

        var centro = await guardaVolti(cg, &a)
        if centro == nil { centro = await soggetto(cg) }
        if let c = centro { a.centroX = Float(c.midX); a.centroY = Float(c.midY) }
        return a
    }

    /// Secondo sguardo da vicino, solo per le foto che competono in un gruppo.
    static func raffina(_ a: Analisi, _ cg: CGImage) async -> Analisi {
        var b = a
        var zona = await guardaVolti(cg, &b)
        if zona == nil { zona = await soggetto(cg) }
        var ritaglio = cg
        if let zona {
            let r = zona.insetBy(dx: -zona.width * 0.15, dy: -zona.height * 0.15).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            let px = CGRect(x: r.minX * CGFloat(cg.width), y: r.minY * CGFloat(cg.height), width: r.width * CGFloat(cg.width), height: r.height * CGFloat(cg.height)).integral
            if px.width > 80, px.height > 80, let c = cg.cropping(to: px) { ritaglio = c }
        }
        b.nitidezzaSoggetto = misure(ritaglio, lato: 640)?.nitidezza ?? a.nitidezza
        b.raffinata = true
        return b
    }

    // MARK: Argomenti e testo

    private static let conTesto: Set<String> = ["document", "receipt", "printed_page", "handwriting", "sign", "ticket", "whiteboard", "chalkboard", "newspaper", "credit_card", "passport", "map"]

    /// Che cosa si vede e che cosa c'è scritto. Il testo si legge solo dove può servire: è la parte lenta.
    static func leggi(_ a: PHAsset, _ v: Voce, servizio: Bool, calendario: Calendar) async -> Nucleo.Contenuto? {
        guard let piccola = await Archivista.miniatura(a, lato: latoMiniatura) else { return nil }
        var c = Nucleo.Contenuto()
        #if targetEnvironment(simulator)
        // Nel simulatore Vision risponde "cielo notturno" a ogni foto (misurato): si usano gli argomenti che ha trovato su macOS nelle stesse immagini.
        c.temi = await TemiDiProva.per(a)
        #else
        var classi = ClassifyImageRequest(); prepara(&classi)
        if let o = try? await classi.perform(on: piccola, orientation: nil) {
            for x in o.filter({ $0.confidence >= 0.2 }).sorted(by: { $0.confidence > $1.confidence }).prefix(16) { c.temi[x.identifier] = UInt8(min(100, x.confidence * 100)) }
        }
        #endif
        let schermata = v.tratti.contains(.screenshot)
        guard !v.video, schermata || servizio || c.temi.contains(where: { conTesto.contains($0.key) && $0.value >= 40 }) else { return c }
        guard let grande = await Archivista.miniatura(a, lato: 1800) else { return c }
        var testo = RecognizeTextRequest(); prepara(&testo)
        testo.recognitionLevel = .accurate; testo.usesLanguageCorrection = true
        testo.recognitionLanguages = [Locale.Language(identifier: "it-IT"), Locale.Language(identifier: "en-US")]
        guard let righe = try? await testo.perform(on: grande, orientation: nil).compactMap({ $0.topCandidates(1).first?.string }) else { return c }
        let intero = righe.joined(separator: "\n")
        c.letto = true
        c.testo = String(Testo.liscio(intero).prefix(1_500))
        if schermata { c.appunto = Appunto.capisci(intero, scattata: v.data, calendario: calendario) }
        return c
    }

    // MARK: Volti

    /// Aggiorna i voti sui volti e restituisce il riquadro che li contiene, origine in alto a sinistra.
    private static func guardaVolti(_ cg: CGImage, _ a: inout Analisi) async -> CGRect? {
        var punti = DetectFaceLandmarksRequest(); prepara(&punti)
        guard let trovati = try? await punti.perform(on: cg, orientation: nil) else { return nil }
        // Le persone minuscole sullo sfondo non sono il soggetto.
        let volti = trovati.filter { $0.boundingBox.width > 0.035 }
        guard !volti.isEmpty else { a.volti = 0; return nil }
        a.volti = volti.count
        var qualita = DetectFaceCaptureQualityRequest(); prepara(&qualita)
        qualita.inputFaceObservations = volti
        if let q = try? await qualita.perform(on: cg, orientation: nil) {
            let voti = q.compactMap { $0.captureQuality?.score }
            if !voti.isEmpty { a.qualitaVolti = voti.reduce(0, +) / Float(voti.count) }
        }
        let lato = CGSize(width: cg.width, height: cg.height)
        var occhi: Float = 1
        for v in volti where v.boundingBox.width * lato.width > 60 {
            guard let l = v.landmarks else { continue }
            let aperti = [l.leftEye, l.rightEye].compactMap { apertura($0.pointsInImageCoordinates(lato, origin: .upperLeft)) }
            // Di profilo o con un occhio coperto vale quello che si vede meglio.
            if let m = aperti.max() { occhi = min(occhi, m) }
        }
        a.occhi = occhi
        let tutti = volti.map { r -> CGRect in
            let b = r.boundingBox
            return CGRect(x: b.origin.x, y: 1 - b.origin.y - b.height, width: b.width, height: b.height)
        }.reduce(CGRect.null) { $0.union($1) }
        return tutti
    }

    /// Da 0 (chiuso) a 1 (aperto): altezza dell'occhio divisa per la larghezza.
    static func apertura(_ p: [CGPoint]) -> Float? {
        guard p.count >= 4 else { return nil }
        var massimo = 0.0, estremi = (p[0], p[1])
        for i in p.indices { for j in (i + 1)..<max(i + 1, p.count) {
            let d = hypot(p[i].x - p[j].x, p[i].y - p[j].y)
            if d > massimo { massimo = d; estremi = (p[i], p[j]) }
        } }
        guard massimo > 4 else { return nil }
        let (u, v) = estremi
        let nx = -(v.y - u.y) / massimo, ny = (v.x - u.x) / massimo
        let quote = p.map { ($0.x - u.x) * nx + ($0.y - u.y) * ny }
        let rapporto = (quote.max()! - quote.min()!) / massimo
        return Float(max(0, min(1, (rapporto - 0.10) / 0.16)))
    }

    private static func soggetto(_ cg: CGImage) async -> CGRect? {
        var r = GenerateAttentionBasedSaliencyImageRequest(); prepara(&r)
        guard let o = try? await r.perform(on: cg, orientation: nil), let primo = o.salientObjects.max(by: { $0.confidence < $1.confidence }) else { return nil }
        let x = [primo.topLeft.x, primo.topRight.x, primo.bottomLeft.x, primo.bottomRight.x], y = [primo.topLeft.y, primo.topRight.y, primo.bottomLeft.y, primo.bottomRight.y]
        return CGRect(x: x.min()!, y: 1 - y.max()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
    }

    // MARK: Pixel

    static func griglia(_ cg: CGImage) -> Griglia? {
        let w = Griglia.colonne, h = Griglia.righe(larghezza: cg.width, altezza: cg.height)
        // Prima una riduzione a un multiplo esatto, poi la media vera delle celle: ridurre in un colpo solo salterebbe dei pixel.
        let k = 6, W = w * k, H = h * k
        var b = [UInt8](repeating: 0, count: W * H * 4)
        let ok = b.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
            return true
        }
        guard ok else { return nil }
        var s = [Int](repeating: 0, count: w * h * 3)
        for y in 0..<H { for x in 0..<W { let i = (y * W + x) * 4, q = (y / k * w + x / k) * 3; s[q] += Int(b[i]); s[q + 1] += Int(b[i + 1]); s[q + 2] += Int(b[i + 2]) } }
        return Griglia(celle: s.map { UInt8($0 / (k * k)) }, righe: h)
    }

    static func misure(_ cg: CGImage, lato: Int) -> MisurePixel? {
        let k = min(1, Double(lato) / Double(max(cg.width, cg.height)))
        let w = Int(Double(cg.width) * k), h = Int(Double(cg.height) * k)
        guard w >= 32, h >= 32 else { return nil }
        var y = [UInt8](repeating: 0, count: w * h)
        let ok = y.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .medium
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? Pixel.misura(y, larghezza: w, altezza: h) : nil
    }

    #if targetEnvironment(simulator)
    private static func improntaFinta(_ cg: CGImage) -> Impronta? {
        let n = 16
        var b = [UInt8](repeating: 0, count: n * n * 4)
        guard let c = CGContext(data: &b, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high; c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        let v = (0..<n * n).flatMap { i in (0..<3).map { Float(b[i * 4 + $0]) } }, m = v.reduce(0, +) / Float(v.count)
        return Impronta(originale: v.map { $0 - m })
    }
    #endif

    private static func numeri(_ o: FeaturePrintObservation) -> [Float] {
        switch o.elementType {
        case .float: o.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        case .double: o.data.withUnsafeBytes { $0.bindMemory(to: Double.self).map(Float.init) }
        @unknown default: []
        }
    }

    /// Nel simulatore non c'è il motore neurale: si passa dal processore.
    private static func prepara(_ r: inout some VisionRequest) {
        #if targetEnvironment(simulator)
        for d in MLComputeDevice.allComputeDevices { if case .cpu = d { r.setComputeDevice(d, for: .main) } }
        #endif
    }
}

#if targetEnvironment(simulator)
/// Gli argomenti trovati da Vision su macOS nelle foto di prova, per nome del file.
enum TemiDiProva {
    private static let tutti: [String: [String: UInt8]] = UserDefaults.standard.string(forKey: "temiDiProva").flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }.flatMap { try? JSONDecoder().decode([String: [String: UInt8]].self, from: $0) } ?? [:]
    static func per(_ a: PHAsset) async -> [String: UInt8] {
        guard !tutti.isEmpty, let n = await Archivista.risorse(a).first?.originalFilename else { return [:] }
        return tutti[(n as NSString).deletingPathExtension] ?? [:]
    }
}
#endif
