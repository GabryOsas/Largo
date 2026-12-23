import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Photos
import UIKit
import Nucleo

/// Una musica pronta per il montaggio.
struct Brano: Identifiable, Hashable {
    var id: String { url.path }
    var nome: String
    var autore: String? = nil
    var url: URL

    /// Musiche di pubblico dominio (CC0) dentro l'app.
    static let compresi: [Brano] = {
        guard let u = Bundle.main.url(forResource: "musiche", withExtension: "json"), let d = try? Data(contentsOf: u), let x = try? JSONDecoder().decode([[String: String]].self, from: d) else { return [] }
        return x.compactMap { m in m["file"].flatMap { Bundle.main.url(forResource: ($0 as NSString).deletingPathExtension, withExtension: ($0 as NSString).pathExtension) }.map { Brano(nome: m["nome"] ?? "Musica", autore: m["autore"], url: $0) } }
    }()
}

/// Monta il film: tagli netti a tempo, foto a tutto schermo e, quando l'orientamento è diverso, impilate in fasce.
enum Regista {
    struct Scena: Sendable, Equatable {
        var voci: [Voce]
        /// Quando compare ognuna.
        var entrate: [Double]
        var fine: Double
        var inizio: Double { entrate[0] }
    }
    struct Progetto: Sendable { var scene: [Scena]; var verticale: Bool; var durata: Double { scene.last?.fine ?? 0 } }

    static func progetta(_ voci: [Voce], battiti: [Double]) -> Progetto {
        let largo = voci.filter { $0.larghezza > $0.altezza }.count
        let verticale = largo * 2 <= voci.count
        let tagli = Montaggio.tagli(battiti: battiti, video: voci.map(\.video))
        var scene: [Scena] = []
        for (v, t) in zip(voci, tagli) {
            let r = Double(v.larghezza) / Double(max(1, v.altezza))
            let fuori = !v.video && (verticale ? r > 1.15 : r < 0.87)
            if fuori, let u = scene.last, u.voci.count < 3, u.voci.allSatisfy({ x in let q = Double(x.larghezza) / Double(max(1, x.altezza)); return !x.video && (verticale ? q > 1.15 : q < 0.87) }) {
                scene[scene.count - 1].voci.append(v); scene[scene.count - 1].entrate.append(t.inizio); scene[scene.count - 1].fine = t.fine
            } else { scene.append(Scena(voci: [v], entrate: [t.inizio], fine: t.fine)) }
        }
        return Progetto(scene: scene, verticale: verticale)
    }

    // MARK: Musica

    struct Suono: @unchecked Sendable { var buffer: AVAudioPCMBuffer; var battiti: [Double]; var durata: Double }

    static func ascolta(_ u: URL, massimo: Double = 120) throws -> Suono {
        let aperto = u.startAccessingSecurityScopedResource()
        defer { if aperto { u.stopAccessingSecurityScopedResource() } }
        let f = try AVAudioFile(forReading: u)
        let sr = f.processingFormat.sampleRate
        let n = AVAudioFrameCount(min(Double(f.length), massimo * sr))
        guard n > 0, let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: n) else { throw Guaio("Questa musica non si può leggere.") }
        try f.read(into: b, frameCount: n)
        let passo = 512, canali = Int(b.format.channelCount), tot = Int(b.frameLength)
        guard let d = b.floatChannelData, tot > passo else { throw Guaio("Questa musica è troppo breve.") }
        var e = [Float](); e.reserveCapacity(tot / passo)
        var i = 0
        while i + passo <= tot {
            var s: Float = 0
            for c in 0..<canali { let p = d[c] + i; for k in 0..<passo { s += p[k] * p[k] } }
            e.append((s / Float(passo * canali)).squareRoot()); i += passo
        }
        return Suono(buffer: b, battiti: Montaggio.battiti(energia: e, passo: Double(passo) / sr), durata: Double(tot) / sr)
    }

    /// La musica lunga quanto il film, con una chiusura dolce. Se finisce prima, ricomincia da un battito.
    private static func accorcia(_ s: Suono, durata: Double, in u: URL) throws {
        let f = s.buffer.format, sr = f.sampleRate, tot = Int(durata * sr), lunga = Int(s.buffer.frameLength)
        guard let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(tot)), let da = s.buffer.floatChannelData, let a = b.floatChannelData else { throw Guaio("Memoria insufficiente per la musica.") }
        b.frameLength = AVAudioFrameCount(tot)
        let sfuma = min(tot, Int(1.8 * sr))
        for c in 0..<Int(f.channelCount) { for i in 0..<tot {
            let k = Float(min(1, Double(tot - i) / Double(sfuma)))
            a[c][i] = da[c][i % lunga] * k * k
        } }
        let o = try AVAudioFile(forWriting: u, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sr, AVNumberOfChannelsKey: f.channelCount, AVEncoderBitRateKey: 192_000], commonFormat: f.commonFormat, interleaved: f.isInterleaved)
        try o.write(from: b)
    }

    // MARK: Immagini

    private struct Quadro { var immagine: CIImage; var fuoco: CGPoint; var fotogrammi: Filmino? }

    /// Fotogrammi di un video in ordine, già dritti e in colori normali.
    private final class Filmino {
        let lettore: AVAssetReader, uscita: AVAssetReaderVideoCompositionOutput
        let inizio: Double
        var ultimo: (Double, CIImage)?
        init?(_ a: AVAsset, durata: Double) async throws {
            let tracce = try await a.loadTracks(withMediaType: .video), tot = try await a.load(.duration).seconds
            guard !tracce.isEmpty else { return nil }
            let c = try await AVMutableVideoComposition.videoComposition(withPropertiesOf: a)
            c.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2; c.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2; c.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
            c.frameDuration = CMTime(value: 1, timescale: 30)
            lettore = try AVAssetReader(asset: a)
            uscita = AVAssetReaderVideoCompositionOutput(videoTracks: tracce, videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            uscita.videoComposition = c; uscita.alwaysCopiesSampleData = false
            // Il centro del video è quasi sempre la parte utile: inizio e fine sono mani che si muovono.
            inizio = max(0, (tot - durata) / 2)
            lettore.timeRange = CMTimeRange(start: CMTime(seconds: inizio, preferredTimescale: 600), duration: CMTime(seconds: durata + 0.2, preferredTimescale: 600))
            guard lettore.canAdd(uscita) else { return nil }
            lettore.add(uscita)
            guard lettore.startReading() else { return nil }
        }
        func a(_ t: Double) -> CIImage? {
            while (ultimo?.0 ?? -1) < t - 1.0 / 60, let b = uscita.copyNextSampleBuffer() {
                if let p = CMSampleBufferGetImageBuffer(b) { ultimo = (CMSampleBufferGetPresentationTimeStamp(b).seconds - inizio, CIImage(cvPixelBuffer: p)) }
            }
            return ultimo?.1
        }
    }

    private static func quadro(_ v: Voce, _ a: PHAsset, _ an: Analisi?, durata: Double, misura: CGSize, _ x: CIContext, _ spazio: CGColorSpace) async throws -> Quadro {
        // Le coordinate di Vision partono dall'alto, quelle di Core Image dal basso.
        let fuoco = CGPoint(x: CGFloat(an?.centroX ?? 0.5), y: 1 - CGFloat(an?.centroY ?? 0.5))
        if v.video, let f = try await Filmino(try await Compressore.apri(a), durata: durata), let prima = f.a(0) { return Quadro(immagine: prima, fuoco: CGPoint(x: 0.5, y: 0.5), fotogrammi: f) }
        let i = try await Immagini.intera(a, lato: 2400)
        guard let c = Archivista.diritta(i) else { throw Guaio("Non riesco a leggere una foto.") }
        return Quadro(immagine: pronta(c, misura, x, spazio), fuoco: fuoco, fotogrammi: nil)
    }

    /// La foto già decodificata, della misura che serve e in memoria condivisa con la scheda grafica: altrimenti verrebbe ricaricata a ogni fotogramma.
    private static func pronta(_ c: CGImage, _ r: CGSize, _ x: CIContext, _ spazio: CGColorSpace) -> CIImage {
        let i = CIImage(cgImage: c)
        // Un po' più grande del quadro, perché l'ingrandimento lento non la sgrani.
        let k = min(1, 1.1 * max(r.width / i.extent.width, r.height / i.extent.height))
        let s = k < 1 ? i.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: k, kCIInputAspectRatioKey: 1]) : i
        let w = Int((i.extent.width * k).rounded(.down)), h = Int((i.extent.height * k).rounded(.down))
        var b: CVPixelBuffer?
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary, kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary, &b)
        guard let b else { return i }
        x.render(s, to: b, bounds: CGRect(x: 0, y: 0, width: w, height: h), colorSpace: spazio)
        return CIImage(cvPixelBuffer: b, options: [.colorSpace: spazio])
    }

    /// Riempie `r` tenendo il soggetto al centro per quanto possibile, con un ingrandimento lentissimo.
    private static func riempi(_ i: CIImage, _ r: CGRect, fuoco: CGPoint, zoom: CGFloat) -> CIImage {
        let e = i.extent, k = max(r.width / e.width, r.height / e.height) * zoom
        let w = e.width * k, h = e.height * k
        let x = min(0, max(r.width - w, r.width / 2 - fuoco.x * w)), y = min(0, max(r.height - h, r.height / 2 - fuoco.y * h))
        return i.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY).concatenating(CGAffineTransform(scaleX: k, y: k)).concatenating(CGAffineTransform(translationX: r.minX + x, y: r.minY + y)))
            .cropped(to: r)
    }

    private static func titolo(_ grande: String, _ piccolo: String, _ s: CGSize) -> CIImage? {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false
        let i = UIGraphicsImageRenderer(size: s, format: f).image { _ in
            func riga(_ t: String, _ corpo: CGFloat, _ y: CGFloat, _ peso: UIFont.Weight) {
                var u = UIFont.systemFont(ofSize: corpo, weight: peso, width: .expanded)
                let m = s.width - 140, w = (t as NSString).size(withAttributes: [.font: u]).width
                if w > m { u = UIFont.systemFont(ofSize: corpo * m / w, weight: peso, width: .expanded) }
                let ombra = NSShadow(); ombra.shadowBlurRadius = 24; ombra.shadowColor = UIColor.black.withAlphaComponent(0.45)
                (t as NSString).draw(at: CGPoint(x: 70, y: y - u.ascender), withAttributes: [.font: u, .foregroundColor: UIColor.white, .shadow: ombra])
            }
            riga(grande, 150, s.height - 200, .heavy); riga(piccolo, 62, s.height - 110, .semibold)
        }
        return i.cgImage.map { CIImage(cgImage: $0) }
    }

    // MARK: Montaggio

    static func monta(_ p: Progetto, asset: [String: PHAsset], analisi: [String: Analisi], titolo t: (String, String), suono: Suono?, avanza: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let misura = p.verticale ? CGSize(width: 1080, height: 1920) : CGSize(width: 1920, height: 1080)
        let cartella = URL.temporaryDirectory.appendingPathComponent("film-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        let muto = cartella.appendingPathComponent("muto.mp4")
        let w = try AVAssetWriter(outputURL: muto, fileType: .mp4)
        let i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: Int(misura.width), AVVideoHeightKey: Int(misura.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 14_000_000], AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]])
        i.expectsMediaDataInRealTime = false
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(misura.width), kCVPixelBufferHeightKey as String: Int(misura.height), kCVPixelBufferIOSurfacePropertiesKey as String: [:]])
        w.add(i)
        guard w.startWriting() else { throw w.error ?? Guaio("Non riesco a creare il film.") }
        w.startSession(atSourceTime: .zero)
        let contesto = CIContext(options: [.cacheIntermediates: false]), spazio = CGColorSpace(name: CGColorSpace.itur_709)!
        let tutto = CGRect(origin: .zero, size: misura), scritta = titolo(t.0, t.1, misura), nero = CIImage(color: .black).cropped(to: tutto)
        let totali = Int((p.durata * 30).rounded())
        var n = 0
        do {
            for s in p.scene {
                var q: [Quadro] = []
                for (k, v) in s.voci.enumerated() {
                    guard let a = asset[v.id] else { throw Guaio("Una foto del film non c'è più.") }
                    q.append(try await quadro(v, a, analisi[v.id], durata: s.fine - s.entrate[k], misura: misura, contesto, spazio))
                }
                let fette = p.verticale ? (0..<q.count).map { k in CGRect(x: 0, y: misura.height - misura.height / CGFloat(q.count) * CGFloat(k + 1), width: misura.width, height: misura.height / CGFloat(q.count)) }
                                        : (0..<q.count).map { k in CGRect(x: misura.width / CGFloat(q.count) * CGFloat(k), y: 0, width: misura.width / CGFloat(q.count), height: misura.height) }
                while n < totali, Double(n) / 30 < s.fine - 1e-6 {
                    try Task.checkCancellation()
                    let ora = Double(n) / 30
                    var f = nero
                    for (k, x) in q.enumerated() where ora >= s.entrate[k] - 1e-6 {
                        let dt = ora - s.entrate[k]
                        let r = q.count == 1 ? tutto : fette[k].insetBy(dx: p.verticale ? 0 : 3, dy: p.verticale ? 3 : 0)
                        let img = x.fotogrammi?.a(dt) ?? x.immagine
                        f = riempi(img, r, fuoco: x.fuoco, zoom: x.fotogrammi == nil ? 1 + 0.018 * CGFloat(dt) : 1).composited(over: f)
                    }
                    if let scritta, ora < 2.4 {
                        let o = min(1, max(0, (2.4 - ora) / 0.5))
                        f = scritta.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: o, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: o, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: o, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: o)]).composited(over: f)
                    }
                    let resta = p.durata - ora
                    if resta < 0.6 { f = f.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: resta / 0.6, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: resta / 0.6, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: resta / 0.6, w: 0)]) }
                    while !i.isReadyForMoreMediaData {
                        guard w.status == .writing else { throw w.error ?? Guaio("Scrittura del film interrotta.") }
                        try await Task.sleep(for: .milliseconds(4))
                    }
                    guard let piscina = ad.pixelBufferPool else { throw Guaio("Memoria insufficiente per il film.") }
                    var b: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, piscina, &b)
                    guard let b else { throw Guaio("Memoria insufficiente per il film.") }
                    contesto.render(f, to: b, bounds: tutto, colorSpace: spazio)
                    guard ad.append(b, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: 30)) else { throw w.error ?? Guaio("Scrittura del film interrotta.") }
                    n += 1
                    if n % 10 == 0 { avanza(Double(n) / Double(max(1, totali))) }
                }
            }
        } catch { w.cancelWriting(); try? FileManager.default.removeItem(at: cartella); throw error }
        i.markAsFinished()
        await w.finishWriting()
        guard w.status == .completed else { throw w.error ?? Guaio("Non riesco a chiudere il film.") }
        guard let suono else { return muto }

        let audio = cartella.appendingPathComponent("musica.m4a"), finale = cartella.appendingPathComponent("\(t.0) \(t.1).mp4")
        let durata = Double(n) / 30
        try accorcia(suono, durata: durata, in: audio)
        let c = AVMutableComposition(), va = AVURLAsset(url: muto), aa = AVURLAsset(url: audio)
        let tratto = CMTimeRange(start: .zero, duration: CMTime(value: CMTimeValue(n), timescale: 30))
        if let v = try await va.loadTracks(withMediaType: .video).first { try c.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)?.insertTimeRange(tratto, of: v, at: .zero) }
        if let a = try await aa.loadTracks(withMediaType: .audio).first { try c.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)?.insertTimeRange(CMTimeRangeGetIntersection(tratto, otherRange: try await a.load(.timeRange)), of: a, at: .zero) }
        guard let e = AVAssetExportSession(asset: c, presetName: AVAssetExportPresetPassthrough) else { return muto }
        try await e.export(to: finale, as: .mp4)
        try? FileManager.default.removeItem(at: muto); try? FileManager.default.removeItem(at: audio)
        return finale
    }
}
