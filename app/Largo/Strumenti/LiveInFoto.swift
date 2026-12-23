import Photos
import Nucleo

/// Trasforma le Live Photo in foto normali: stessa immagine, data, luogo e album, senza il breve video.
enum LiveInFoto {
    /// Restituisce i byte del movimento tolto; zero se nel messaggio di iOS si sceglie di non procedere.
    @MainActor static func converti(_ asset: [PHAsset], avanza: (Int) -> Void) async throws -> Int64 {
        let cartella = URL.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cartella) }
        var coppie: [(vecchio: PHAsset, nuovo: URL)] = [], tolti: Int64 = 0
        for (i, a) in asset.enumerated() {
            try Task.checkCancellation()
            guard let foto = await Archivista.risorse(a, .userInitiated).first(where: { $0.type == .photo }) else { throw Guaio("Non trovo l'originale di una foto.") }
            coppie.append((a, try await Archivista.scarica(foto, in: cartella)))
            tolti += await Archivista.pesa([a]).first?.1.movimento ?? 0
            avanza(i + 1)
        }
        do { try await Archivista.sostituisci(coppie) } catch let e as PHPhotosError where e.code == .userCancelled { return 0 }
        return tolti
    }
}
