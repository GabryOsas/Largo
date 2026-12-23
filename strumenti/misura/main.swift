import CoreGraphics
import CoreML
import Foundation
import ImageIO
import Vision

// Scrive, per ogni immagine di una cartella, l'impronta grezza di Vision e le misure usate dall'app.
// Serve a scegliere le soglie su numeri veri: main <cartella> <uscita.json>
let cartella = URL(fileURLWithPath: CommandLine.arguments[1]), uscita = URL(fileURLWithPath: CommandLine.arguments[2])
let file = try FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)
    .filter { ["jpg", "png"].contains($0.pathExtension) }.sorted { $0.lastPathComponent < $1.lastPathComponent }

func apri(_ u: URL, _ lato: Int) -> CGImage? {
    guard let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: lato] as CFDictionary)
}

var righe: [[String: Any]] = []
let via = Date()
// "Togli lo sfondo" con lo stesso codice dell'app: nel simulatore il modello non gira.
if ProcessInfo.processInfo.environment["SFONDO"] != nil {
    for u in file {
        guard let c = apri(u, 1200) else { continue }
        let t = Date(), nome = u.deletingPathExtension().lastPathComponent
        do {
            guard let m = try await Occhio.soggetti(c) else { print(nome, "nessun soggetto"); continue }
            guard let r = try Occhio.ritaglia(m, m.allInstances, da: c) else { print(nome, "ritaglio vuoto"); continue }
            print(nome, "soggetti", m.allInstances.count, "misure", c.width, c.height, "ritaglio", r.width, r.height, String(format: "%.2f s", Date().timeIntervalSince(t)))
            if let d = CGImageDestinationCreateWithURL(uscita.deletingLastPathComponent().appendingPathComponent("sfondo-\(nome).png") as CFURL, "public.png" as CFString, 1, nil) { CGImageDestinationAddImage(d, r, nil); CGImageDestinationFinalize(d) }
        } catch { print(nome, "errore", error) }
    }
    exit(0)
}
for u in file {
    guard let c = apri(u, Occhio.latoMiniatura) else { print("illeggibile", u.lastPathComponent); continue }
    var r: [String: Any] = ["nome": u.deletingPathExtension().lastPathComponent, "w": c.width, "h": c.height]
    do {
        var q = GenerateImageFeaturePrintRequest()
        // Nel simulatore si misura quello che fa l'app (processore) e, a parte, quello che succede lasciando scegliere a Vision.
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["LIBERO"] == nil { for d in MLComputeDevice.allComputeDevices { if case .cpu = d { q.setComputeDevice(d, for: .main) } } }
        #endif
        let o = try await q.perform(on: c, orientation: nil)
        r["tipo"] = "\(o.elementType)"; r["quanti"] = o.elementCount; r["byte"] = o.data.count; r["impronta"] = o.data.base64EncodedString()
    } catch { r["errore"] = "\(error)" }
    // Solo impronta e disposizione, senza i giudizi più lenti.
    if ProcessInfo.processInfo.environment["SOLO"] != nil {
        if let b = r["impronta"] as? String, let d = Data(base64Encoded: b), let v = Impronta(originale: d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) })?.v { r["compressa"] = Data(v.map { UInt8(bitPattern: $0) }).base64EncodedString() }
        r["impronta"] = nil; r["firma"] = String(Occhio.misure(c, lato: Occhio.latoMiniatura)?.firma ?? 0); righe.append(r)
        try JSONSerialization.data(withJSONObject: righe).write(to: uscita); print(righe.count, u.lastPathComponent, Date().timeIntervalSince(via)); fflush(stdout); continue
    }
    let a = await Occhio.guarda(c, contenuto: Date())
    // Quella che userebbe davvero l'app, con lo stesso percorso.
    if let v = a.impronta?.v { r["compressa"] = Data(v.map { UInt8(bitPattern: $0) }).base64EncodedString() }
    r["firma"] = String(a.firma); r["nitidezza"] = a.nitidezza; r["luce"] = a.luce; r["contrasto"] = a.contrasto; r["estetica"] = a.estetica
    r["servizio"] = a.servizio; r["volti"] = a.volti; r["occhi"] = a.occhi; r["qualitaVolti"] = a.qualitaVolti
    r["difetto"] = a.difetto?.rawValue ?? ""
    righe.append(r)
    // Si scrive a ogni foto: se qualcosa si blocca, resta quello che c'è.
    try JSONSerialization.data(withJSONObject: righe).write(to: uscita)
    print(righe.count, u.lastPathComponent, Date().timeIntervalSince(via)); fflush(stdout)
}
print("\(righe.count) immagini in \(Date().timeIntervalSince(via)) s, revisione \(GenerateImageFeaturePrintRequest().revision)")
try JSONSerialization.data(withJSONObject: righe).write(to: uscita)

// Quanto impiega il modello "Dettaglio" su un riquadro, con e senza acceleratori.
if CommandLine.arguments.count > 3 {
    for (nome, dove) in [("solo processore", MLComputeUnits.cpuOnly), ("tutto", .all)] {
        #if targetEnvironment(simulator)
        if dove == .all { continue }
        #endif
        do {
            let g = MLModelConfiguration(); g.computeUnits = dove
            let t0 = Date(), m = try await MLModel.load(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]), configuration: g), t1 = Date()
            let k = m.modelDescription.inputDescriptionsByName.keys.first!, x = try MLMultiArray(shape: [1, 3, 256, 256], dataType: .float32)
            for i in 0..<x.count { x[i] = 0.5 }
            var tempi: [Double] = []
            for _ in 0..<3 { let t = Date(); _ = try await m.prediction(from: MLDictionaryFeatureProvider(dictionary: [k: x])); tempi.append(Date().timeIntervalSince(t)) }
            print("Dettaglio,", nome, "- apertura", t1.timeIntervalSince(t0), "s, riquadri", tempi)
        } catch { print("Dettaglio,", nome, "errore:", error) }
    }
}
