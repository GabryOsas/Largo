import ImageIO
import MapKit
import Photos
import SwiftUI
import Nucleo

/// Le informazioni di una foto, come in Foto: quando, dove, con che cosa e quanto pesa.
struct Informazioni: View {
    var id: String
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var file: String?
    @State private var scatto: Scatto?
    @State private var posto: String?

    private struct Scatto { var fotocamera: String?, obiettivo: String?, esposizione: String? }

    var body: some View {
        let v = libreria.voce(id), a = libreria.analisi(id)
        NavigationStack {
            List {
                if let v {
                    Section {
                        if let d = v.data { riga("Data", "\(d.giornoCompleto), \(d.ora)") }
                        riga("Spazio", v.testoPeso)
                        riga("Dimensioni", "\(v.larghezza) × \(v.altezza)" + (v.video ? "" : ", \(megapixel(v))"))
                        if v.video { riga("Durata", Formati.durata(v.durata)) }
                        if let file { riga("Nome", file) }
                        if v.tratti.contains(.live), v.movimento > 0 { riga("Movimento Live", Formati.byte(v.movimento)) }
                    }
                    if let s = scatto, s.fotocamera != nil || s.esposizione != nil {
                        Section {
                            if let f = s.fotocamera { riga("Fotocamera", f) }
                            if let o = s.obiettivo { riga("Obiettivo", o) }
                            if let e = s.esposizione { riga("Scatto", e) }
                        }
                    }
                    if let d = a?.difetto { Section { riga("Perché è fra le venute male", d.rawValue) } }
                    if let la = v.latitudine, let lo = v.longitudine {
                        let c = CLLocationCoordinate2D(latitude: la, longitude: lo)
                        Section {
                            Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 1800, longitudinalMeters: 1800)), interactionModes: []) { Marker(posto ?? "", coordinate: c) }
                                .frame(height: 190).listRowInsets(EdgeInsets())
                            if let posto { Text(posto) }
                        }
                    }
                }
            }
            .navigationTitle("Informazioni").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.tint(.primary) } }
        }
        .presentationBackground(Color(.systemGroupedBackground))
        .task { await leggi() }
    }

    private func riga(_ t: String, _ x: String) -> some View { LabeledContent(t) { Text(x).multilineTextAlignment(.trailing).textSelection(.enabled) } }
    private func megapixel(_ v: Voce) -> String { String(format: "%.0f MP", max(1, Double(v.pixel) / 1e6)) }

    private func leggi() async {
        guard let a = libreria.asset[id] else { return }
        file = await Archivista.risorse(a, .userInitiated).first { $0.type == .photo || $0.type == .video }?.originalFilename
        if a.mediaType == .image { scatto = await Self.exif(a) }
        if let l = a.location { posto = await Posti.nome(l) }
    }

    private static func exif(_ a: PHAsset) async -> Scatto? {
        let o = PHImageRequestOptions(); o.isNetworkAccessAllowed = false; o.deliveryMode = .highQualityFormat; o.version = .original
        let dati: Data? = await withCheckedContinuation { c in PHImageManager.default().requestImageDataAndOrientation(for: a, options: o) { d, _, _, _ in c.resume(returning: d) } }
        guard let dati, let s = CGImageSourceCreateWithData(dati as CFData, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] else { return nil }
        let t = p[kCGImagePropertyTIFFDictionary] as? [CFString: Any], e = p[kCGImagePropertyExifDictionary] as? [CFString: Any]
        var x: [String] = []
        if let f = e?[kCGImagePropertyExifFocalLenIn35mmFilm] as? Double { x.append("\(Int(f)) mm") }
        if let f = e?[kCGImagePropertyExifFNumber] as? Double { x.append("ƒ/" + String(format: "%.1f", f).replacingOccurrences(of: ".", with: ",")) }
        if let f = e?[kCGImagePropertyExifExposureTime] as? Double, f > 0 { x.append(f < 1 ? "1/\(Int((1 / f).rounded())) s" : "\(Int(f)) s") }
        if let i = (e?[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first { x.append("ISO \(i)") }
        return Scatto(fotocamera: t?[kCGImagePropertyTIFFModel] as? String, obiettivo: e?[kCGImagePropertyExifLensModel] as? String, esposizione: x.isEmpty ? nil : x.joined(separator: ", "))
    }
}

/// Nomi dei luoghi, chiesti ad Apple una volta sola per zona.
@MainActor enum Posti {
    private static var noti: [String: String] = [:]
    static func nome(_ l: CLLocation) async -> String? {
        let k = String(format: "%.2f,%.2f", l.coordinate.latitude, l.coordinate.longitude)
        if let n = noti[k] { return n }
        guard let r = MKReverseGeocodingRequest(location: l), let m = try? await r.mapItems.first else { return nil }
        let n = m.addressRepresentations?.cityName ?? m.name
        noti[k] = n
        return n
    }
}
