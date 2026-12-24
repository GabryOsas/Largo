import AVFoundation
import os
import Photos
import UIKit
import VideoToolbox
import Nucleo

/// Ricodifica un video in HEVC con un peso deciso prima, conservando HDR, audio, orientamento e dati.
enum Compressore {
    enum Qualita: Int, CaseIterable, Identifiable {
        case massima, alta, compatta
        var id: Int { rawValue }
        var nome: String { switch self { case .massima: "Stessa risoluzione"; case .alta: "1080p"; case .compatta: "720p" } }
        /// Lato corto massimo.
        var lato: Int { switch self { case .massima: .max; case .alta: 1080; case .compatta: 720 } }
        var bitPerPixel: Double { switch self { case .massima: 0.062; case .alta: 0.075; case .compatta: 0.085 } }
    }

    static func misura(_ w: Int, _ h: Int, _ q: Qualita) -> (Int, Int) {
        let k = min(1, Double(q.lato) / Double(max(1, min(w, h))))
        return (Int((Double(w) * k / 2).rounded()) * 2, Int((Double(h) * k / 2).rounded()) * 2)
    }

    /// Bit al secondo. Oltre i 30 fotogrammi i successivi costano meno, perché si somigliano di più.
    static func bitrate(_ w: Int, _ h: Int, fps: Double, _ q: Qualita) -> Int {
        let f = fps <= 30 ? max(12, fps) : 30 * pow(fps / 30, 0.6)
        return Int(Double(w * h) * f * q.bitPerPixel)
    }

    /// Peso previsto senza aprire il video.
    static func previsto(_ v: Voce, _ q: Qualita) -> Int64 {
        let (w, h) = misura(v.larghezza, v.altezza, q)
        let fps = v.tratti.contains(.rallenty) ? 120.0 : 30
        return Int64((Double(bitrate(w, h, fps: fps, q)) + 192_000) * v.durata / 8)
    }

    /// Vale la pena solo se si risparmia almeno un quinto.
    static func conviene(_ v: Voce, _ q: Qualita) -> Bool { Double(previsto(v, q)) < Double(v.peso) * 0.8 }

    static func apri(_ a: PHAsset, progresso: (@Sendable (Double) -> Void)? = nil) async throws -> AVAsset {
        let o = PHVideoRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .highQualityFormat; o.version = .current
        if let progresso { o.progressHandler = { p, _, _, _ in progresso(p) } }
        return try await withCheckedThrowingContinuation { c in
            PHImageManager.default().requestAVAsset(forVideo: a, options: o) { v, _, info in
                nonisolated(unsafe) let x = v
                if let x { c.resume(returning: x) } else { c.resume(throwing: (info?[PHImageErrorKey] as? Error) ?? Guaio("Non riesco ad aprire questo video.")) }
            }
        }
    }

    static func comprimi(_ asset: AVAsset, in u: URL, _ q: Qualita, tratto: CMTimeRange? = nil, progresso: @escaping @Sendable (Double) -> Void) async throws {
        guard let video = try await asset.loadTracks(withMediaType: .video).first else { throw Guaio("Questo file non contiene un video.") }
        let (misura0, verso, fps0, tratti, formati) = try await video.load(.naturalSize, .preferredTransform, .nominalFrameRate, .mediaCharacteristics, .formatDescriptions)
        let (durata, meta) = try await asset.load(.duration, .metadata)
        // Un tratto solo è l'anteprima: si guarda e basta, l'audio non serve.
        let muto = tratto != nil, tratto = tratto ?? CMTimeRange(start: .zero, duration: durata)
        let hdr = tratti.contains(.containsHDRVideo)
        let fps = fps0 > 0 ? Double(fps0) : 30
        let (w, h) = misura(Int(abs(misura0.width)), Int(abs(misura0.height)), q)

        let lettore = try AVAssetReader(asset: asset)
        lettore.timeRange = tratto
        let pixel = hdr ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let uv = AVAssetReaderTrackOutput(track: video, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: pixel])
        uv.alwaysCopiesSampleData = false
        guard lettore.canAdd(uv) else { throw Guaio("Questo video ha un formato che non so leggere.") }
        lettore.add(uv)

        let scrittore = try AVAssetWriter(outputURL: u, fileType: .mov)
        scrittore.metadata = meta
        scrittore.shouldOptimizeForNetworkUse = true
        let compressione: [String: Any] = [AVVideoAverageBitRateKey: bitrate(w, h, fps: fps, q), AVVideoExpectedSourceFrameRateKey: Int(fps.rounded()), AVVideoMaxKeyFrameIntervalDurationKey: 2,
                                           AVVideoProfileLevelKey: (hdr ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel) as String]
        var regole: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: w, AVVideoHeightKey: h, AVVideoScalingModeKey: AVVideoScalingModeResizeAspectFill, AVVideoCompressionPropertiesKey: compressione]
        if let c = colori(formati.first) { regole[AVVideoColorPropertiesKey] = c }
        let iv = AVAssetWriterInput(mediaType: .video, outputSettings: regole)
        iv.expectsMediaDataInRealTime = false
        iv.transform = verso
        guard scrittore.canAdd(iv) else { throw Guaio("Questo video ha un formato che non so scrivere.") }
        scrittore.add(iv)

        // L'audio passa com'è: è già piccolo e non perde nulla.
        var coppie: [(AVAssetReaderTrackOutput, AVAssetWriterInput)] = [(uv, iv)]
        for t in try await (muto ? [] : asset.loadTracks(withMediaType: .audio)) {
            let f = try await t.load(.formatDescriptions).first
            let ua = AVAssetReaderTrackOutput(track: t, outputSettings: nil), ia = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: f)
            if lettore.canAdd(ua), scrittore.canAdd(ia) { lettore.add(ua); scrittore.add(ia); coppie.append((ua, ia)) }
        }
        guard lettore.startReading() else { throw lettore.error ?? Guaio("Non riesco a leggere questo video.") }
        guard scrittore.startWriting() else { throw scrittore.error ?? Guaio("Non riesco a scrivere il video.") }
        scrittore.startSession(atSourceTime: tratto.start)

        nonisolated(unsafe) let l = lettore, s = scrittore
        let ferma = OSAllocatedUnfairLock(initialState: false)
        let inizio = tratto.start.seconds, lunga = max(0.01, tratto.duration.seconds)
        await withTaskCancellationHandler {
            await withTaskGroup(of: Void.self) { g in
                for (i, c) in coppie.enumerated() {
                    nonisolated(unsafe) let (da, a) = c
                    g.addTask {
                        await travasa(da, a, s, ferma, "largo.travaso.\(i)") { t in if i == 0 { progresso(min(1, (t - inizio) / lunga)) } }
                    }
                }
            }
        } onCancel: { ferma.withLock { $0 = true } }
        // Il lettore si chiude solo adesso che nessuno legge più: farlo durante una lettura è vietato da Apple e faceva cadere l'app.
        if l.status == .reading { l.cancelReading() }
        if Task.isCancelled { s.cancelWriting(); try? FileManager.default.removeItem(at: u); throw CancellationError() }
        guard s.status == .writing else { throw s.error ?? Guaio("Scrittura del video interrotta.") }
        guard l.status == .completed else { s.cancelWriting(); throw l.error ?? Guaio("Lettura del video interrotta.") }
        s.endSession(atSourceTime: tratto.end)
        await s.finishWriting()
        guard s.status == .completed else { throw s.error ?? Guaio("Scrittura del video interrotta.") }
    }

    /// Sposta i campioni finché ce ne sono. Se la scrittura si interrompe, si annulla o resta ferma un minuto esce, invece di aspettare per sempre.
    private static func travasa(_ da: AVAssetReaderTrackOutput, _ a: AVAssetWriterInput, _ s: AVAssetWriter, _ ferma: OSAllocatedUnfairLock<Bool>, _ nome: String, _ tempo: @escaping @Sendable (Double) -> Void) async {
        nonisolated(unsafe) let da = da, a = a, s = s
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            DispatchQueue(label: nome, qos: .userInitiated).async {
                // Si contano le attese e non l'orologio: con l'app sospesa il tempo passa ma il lavoro è fermo per davvero.
                var n = 0, attese = 0
                while s.status == .writing, !ferma.withLock({ $0 }) {
                    guard a.isReadyForMoreMediaData else { attese += 1; if attese > 20_000 { break }; usleep(3_000); continue }
                    attese = 0
                    let continua = autoreleasepool { () -> Bool in
                        guard let b = da.copyNextSampleBuffer() else { return false }
                        n += 1
                        if n % 15 == 0 { tempo(CMSampleBufferGetPresentationTimeStamp(b).seconds) }
                        return a.append(b)
                    }
                    if !continua { break }
                }
                if s.status == .writing { a.markAsFinished() }
                c.resume()
            }
        }
    }

    private static func colori(_ f: CMFormatDescription?) -> [String: Any]? {
        guard let f, let p = CMFormatDescriptionGetExtension(f, extensionKey: kCMFormatDescriptionExtension_ColorPrimaries), let t = CMFormatDescriptionGetExtension(f, extensionKey: kCMFormatDescriptionExtension_TransferFunction),
              let m = CMFormatDescriptionGetExtension(f, extensionKey: kCMFormatDescriptionExtension_YCbCrMatrix) else { return nil }
        return [AVVideoColorPrimariesKey: p, AVVideoTransferFunctionKey: t, AVVideoYCbCrMatrixKey: m]
    }

    /// Il file nuovo deve durare quanto il vecchio e pesare meno, altrimenti si tiene l'originale.
    static func valido(_ u: URL, durata: Double, prima: Int64) async -> Int64? {
        guard let n = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? Int64, n > 0, n < prima * 9 / 10 else { return nil }
        guard let d = try? await AVURLAsset(url: u).load(.duration).seconds, abs(d - durata) < max(0.5, durata * 0.01) else { return nil }
        return n
    }

    static func fotogramma(_ a: AVAsset, _ t: Double, lato: CGFloat = 1600) async throws -> UIImage {
        let g = AVAssetImageGenerator(asset: a)
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: lato, height: lato)
        g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
        return UIImage(cgImage: try await g.image(at: CMTime(seconds: t, preferredTimescale: 600)).image)
    }
}
