import CoreGraphics
import FoundationModels
import ImageIO
import Foundation
import Vision

// Che cosa capisce Vision di ogni immagine: argomenti e testo. Uso: capisce <cartella> <uscita.json>
let cartella = URL(fileURLWithPath: CommandLine.arguments[1]), uscita = URL(fileURLWithPath: CommandLine.arguments[2])
let file = try FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil).filter { ["jpg", "png"].contains($0.pathExtension) }.sorted { $0.lastPathComponent < $1.lastPathComponent }
print("modello Apple:", SystemLanguageModel.default.availability)
func apri(_ u: URL, _ lato: Int) -> CGImage? {
    guard let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: lato] as CFDictionary)
}
var esito: [String: Any] = ["conosciuti": ClassifyImageRequest().supportedIdentifiers.sorted()]
var righe: [[String: Any]] = []
let solo = ProcessInfo.processInfo.environment["SOLO"]
for u in file where solo == nil || u.lastPathComponent.hasPrefix(solo!) {
    var r: [String: Any] = ["nome": u.lastPathComponent]
    if let c = apri(u, 448) {
        let t = Date()
        do { r["temi"] = try await ClassifyImageRequest().perform(on: c, orientation: nil).filter { $0.confidence > 0.08 }.sorted { $0.confidence > $1.confidence }.prefix(14).map { [$0.identifier, String(format: "%.2f", $0.confidence)] } } catch { r["erroreTemi"] = "\(error)" }
        r["tempoTemi"] = Date().timeIntervalSince(t)
    }
    if u.pathExtension == "png", let c = apri(u, 1800) {
        let t = Date()
        do {
            var q = RecognizeTextRequest(); q.recognitionLevel = .accurate; q.recognitionLanguages = [Locale.Language(identifier: "it-IT"), Locale.Language(identifier: "en-US")]; q.usesLanguageCorrection = true
            r["testo"] = try await q.perform(on: c, orientation: nil).compactMap { $0.topCandidates(1).first?.string }
        } catch { r["erroreTesto"] = "\(error)" }
        r["tempoTesto"] = Date().timeIntervalSince(t)
    }
    righe.append(r)
}
esito["immagini"] = righe
try JSONSerialization.data(withJSONObject: esito, options: [.prettyPrinted, .sortedKeys]).write(to: uscita)
print(righe.count, "immagini")
