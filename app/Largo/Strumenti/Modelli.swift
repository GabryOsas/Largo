import CoreGraphics
import CoreML
import UIKit
import Nucleo

/// Pixel RGB in virgola mobile, da 0 a 1.
struct Tela: @unchecked Sendable {
    var w: Int, h: Int
    var p: [Float]
    init(w: Int, h: Int) { self.w = w; self.h = h; p = [Float](repeating: 0, count: w * h * 3) }

    init?(_ i: UIImage, lato: Int) {
        guard let c = Archivista.diritta(i) else { return nil }
        let k = min(1, Double(lato) / Double(max(c.width, c.height)))
        self.init(c, w: max(1, Int((Double(c.width) * k).rounded())), h: max(1, Int((Double(c.height) * k).rounded())))
    }

    init?(_ c: CGImage, w: Int, h: Int) {
        self.init(w: w, h: h)
        var b = [UInt8](repeating: 0, count: w * h * 4)
        guard let x = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        x.interpolationQuality = .high
        x.draw(c, in: CGRect(x: 0, y: 0, width: w, height: h))
        for i in 0..<w * h { p[i * 3] = Float(b[i * 4]) / 255; p[i * 3 + 1] = Float(b[i * 4 + 1]) / 255; p[i * 3 + 2] = Float(b[i * 4 + 2]) / 255 }
    }

    func immagine() -> CGImage? {
        var b = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<w * h { for c in 0..<3 { b[i * 4 + c] = UInt8(max(0, min(255, p[i * 3 + c] * 255 + 0.5))) } }
        return b.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage() }
    }
}

/// I due modelli che lavorano sull'iPhone. Sono dentro l'app: nessuna foto esce dal telefono.
enum Modelli {
    enum Nome: String { case dettaglio = "Dettaglio", colore = "Colore" }

    static func presente(_ n: Nome) -> Bool { Bundle.main.url(forResource: n.rawValue, withExtension: "mlmodelc") != nil }

    private static func carica(_ n: Nome) async throws -> MLModel {
        guard let u = Bundle.main.url(forResource: n.rawValue, withExtension: "mlmodelc") else { throw Guaio("In questa versione dell'app manca il modello.") }
        let c = MLModelConfiguration()
        #if targetEnvironment(simulator)
        c.computeUnits = .cpuOnly
        #else
        c.computeUnits = .all
        #endif
        return try await MLModel.load(contentsOf: u, configuration: c)
    }

    private static func esegui(_ m: MLModel, _ x: MLMultiArray) async throws -> MLMultiArray {
        let ingresso = m.modelDescription.inputDescriptionsByName.keys.first!, uscita = m.modelDescription.outputDescriptionsByName.keys.first!
        let r = try await m.prediction(from: MLDictionaryFeatureProvider(dictionary: [ingresso: x]))
        guard let y = r.featureValue(for: uscita)?.multiArrayValue else { throw Guaio("Il modello non ha risposto.") }
        return y
    }

    /// Legge l'uscita rispettando i passi in memoria, che il Neural Engine può allargare.
    private static func leggi(_ y: MLMultiArray, _ f: (_ v: (Int, Int, Int) -> Float) -> Void) {
        let s = y.strides.map(\.intValue)
        let (a, b, c) = (s[s.count - 3], s[s.count - 2], s[s.count - 1])
        if y.dataType == .float16 {
            y.withUnsafeBufferPointer(ofType: Float16.self) { p in f { Float(p[$0 * a + $1 * b + $2 * c]) } }
        } else {
            y.withUnsafeBufferPointer(ofType: Float.self) { p in f { p[$0 * a + $1 * b + $2 * c] } }
        }
    }

    // MARK: Dettaglio

    /// Ricostruisce il dettaglio quattro volte più fitto, un riquadro alla volta. I bordi si fondono con i vicini.
    static func migliora(_ i: UIImage, avanza: @escaping @Sendable (Double) -> Void) async throws -> UIImage {
        // Le foto grandi ma sfocate si rimpiccioliscono prima: il dettaglio vero che contengono ci sta comunque.
        let lunga = Int(max(i.size.width * i.scale, i.size.height * i.scale))
        #if targetEnvironment(simulator)
        let massimo = 480   // Senza Neural Engine ogni riquadro richiede secondi: per le prove ne bastano pochi.
        #else
        let massimo = 1024
        #endif
        guard let e = Tela(i, lato: min(lunga, massimo)) else { throw Guaio("Non riesco a leggere questa foto.") }
        let m = try await carica(.dettaglio)
        let lato = 256, k = 4, bordo = 16, passo = lato - bordo * 2
        var u = Tela(w: e.w * k, h: e.h * k)
        var peso = [Float](repeating: 0, count: u.w * u.h)
        let colonne = max(1, Int((Double(e.w - bordo * 2) / Double(passo)).rounded(.up))), righe = max(1, Int((Double(e.h - bordo * 2) / Double(passo)).rounded(.up)))
        // Peso di ogni pixel del riquadro: pieno al centro, sfuma verso il bordo.
        let rampa = (0..<lato * k).map { x in min(1, max(0.001, Float(min(x, lato * k - 1 - x)) / Float(bordo * 2 * k - 1))) }
        let x = try MLMultiArray(shape: [1, 3, NSNumber(value: lato), NSNumber(value: lato)], dataType: .float32)
        for r in 0..<righe {
            for c in 0..<colonne {
                try Task.checkCancellation()
                let ox = min(c * passo, max(0, e.w - lato)), oy = min(r * passo, max(0, e.h - lato))
                x.withUnsafeMutableBufferPointer(ofType: Float.self) { p, s in
                    for ch in 0..<3 { for yy in 0..<lato { for xx in 0..<lato {
                        // Oltre il bordo si riflette l'immagine, così il modello non vede una cornice nera.
                        let sx = riflesso(ox + xx, e.w), sy = riflesso(oy + yy, e.h)
                        p[ch * s[1] + yy * s[2] + xx * s[3]] = e.p[(sy * e.w + sx) * 3 + ch]
                    } } }
                }
                let y = try await esegui(m, x)
                leggi(y) { v in
                    for yy in 0..<min(lato * k, u.h - oy * k) { for xx in 0..<min(lato * k, u.w - ox * k) {
                        let q = (oy * k + yy) * u.w + ox * k + xx, f = rampa[xx] * rampa[yy]
                        for ch in 0..<3 { u.p[q * 3 + ch] += f * min(1, max(0, v(ch, yy, xx))) }
                        peso[q] += f
                    } }
                }
                avanza(Double(r * colonne + c + 1) / Double(righe * colonne))
            }
        }
        for q in peso.indices { let f = 1 / max(1e-6, peso[q]); u.p[q * 3] *= f; u.p[q * 3 + 1] *= f; u.p[q * 3 + 2] *= f }
        guard let c = u.immagine() else { throw Guaio("Memoria insufficiente per questa foto.") }
        return UIImage(cgImage: c)
    }

    private static func riflesso(_ x: Int, _ n: Int) -> Int {
        guard n > 1 else { return 0 }
        let m = x % (2 * n - 2)
        return m < n ? m : 2 * n - 2 - m
    }

    // MARK: Colore

    /// Colora una foto in bianco e nero. La luminosità resta quella originale, a piena risoluzione: si aggiunge solo il colore.
    static func colora(_ i: UIImage) async throws -> UIImage {
        guard let c = Archivista.diritta(i), var piena = Tela(i, lato: 4032), let piccola = Tela(c, w: 512, h: 512) else { throw Guaio("Non riesco a leggere questa foto.") }
        let m = try await carica(.colore)
        let x = try MLMultiArray(shape: [1, 3, 512, 512], dataType: .float32)
        x.withUnsafeMutableBufferPointer(ofType: Float.self) { p, s in
            for q in 0..<512 * 512 {
                let g = Lab.grigio(L: Lab.luce(piccola.p[q * 3], piccola.p[q * 3 + 1], piccola.p[q * 3 + 2]))
                for ch in 0..<3 { p[ch * s[1] + (q / 512) * s[2] + (q % 512) * s[3]] = g }
            }
        }
        try Task.checkCancellation()
        let y = try await esegui(m, x)
        var ab = [Float](repeating: 0, count: 512 * 512 * 2)
        leggi(y) { v in for r in 0..<512 { for k in 0..<512 { ab[(r * 512 + k) * 2] = v(0, r, k); ab[(r * 512 + k) * 2 + 1] = v(1, r, k) } } }
        let (w, h) = (piena.w, piena.h)
        piena.p.withUnsafeMutableBufferPointer { b in
            nonisolated(unsafe) let p = b
            ab.withUnsafeBufferPointer { q in
                nonisolated(unsafe) let q = q
                DispatchQueue.concurrentPerform(iterations: h) { r in
                    let fy = max(0, min(511, (Float(r) + 0.5) * 512 / Float(h) - 0.5)), y0 = Int(fy), y1 = min(511, y0 + 1), dy = fy - Float(y0)
                    for k in 0..<w {
                        let fx = max(0, min(511, (Float(k) + 0.5) * 512 / Float(w) - 0.5)), x0 = Int(fx), x1 = min(511, x0 + 1), dx = fx - Float(x0)
                        func n(_ z: Int) -> Float {
                            let a = q[(y0 * 512 + x0) * 2 + z] * (1 - dx) + q[(y0 * 512 + x1) * 2 + z] * dx
                            let c = q[(y1 * 512 + x0) * 2 + z] * (1 - dx) + q[(y1 * 512 + x1) * 2 + z] * dx
                            return a * (1 - dy) + c * dy
                        }
                        let j = (r * w + k) * 3
                        let (R, G, B) = Lab.rgb(L: Lab.luce(p[j], p[j + 1], p[j + 2]), a: n(0), b: n(1))
                        p[j] = R; p[j + 1] = G; p[j + 2] = B
                    }
                }
            }
        }
        guard let e = piena.immagine() else { throw Guaio("Memoria insufficiente per questa foto.") }
        return UIImage(cgImage: e)
    }
}

/// Conversioni fra sRGB e CIE Lab (D65), come quelle con cui è stato addestrato il modello.
enum Lab {
    private static func lineare(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4) }
    private static func gamma(_ v: Float) -> Float { let x = max(0, min(1, v)); return x <= 0.0031308 ? x * 12.92 : 1.055 * powf(x, 1 / 2.4) - 0.055 }

    static func luce(_ r: Float, _ g: Float, _ b: Float) -> Float {
        let y = 0.212671 * lineare(r) + 0.715160 * lineare(g) + 0.072169 * lineare(b)
        return y > 0.008856 ? 116 * cbrtf(y) - 16 : 903.3 * y
    }
    static func grigio(L: Float) -> Float { gamma(L > 8 ? powf((L + 16) / 116, 3) : L / 903.3) }
    static func rgb(L: Float, a: Float, b: Float) -> (Float, Float, Float) {
        let fy = (L + 16) / 116, fx = fy + a / 500, fz = fy - b / 200
        func inv(_ f: Float) -> Float { f > 0.206893 ? f * f * f : (f - 16 / 116) / 7.787 }
        let y = L > 8 ? fy * fy * fy : L / 903.3, x = inv(fx) * 0.950456, z = inv(fz) * 1.088754
        return (gamma(3.240479 * x - 1.537150 * y - 0.498535 * z), gamma(-0.969256 * x + 1.875991 * y + 0.041556 * z), gamma(0.055648 * x - 0.204043 * y + 1.057311 * z))
    }
}
