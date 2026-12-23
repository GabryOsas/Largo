import Foundation

/// Misure dirette sui pixel in bianco e nero di una miniatura. Servono a riconoscere le foto venute male
/// senza farsi ingannare dallo sfondo sfocato di un ritratto: conta la parte più nitida, non la media.
public struct MisurePixel: Sendable, Equatable {
    /// 0 = tutto sfocato, 1 = bordi netti nella parte migliore della foto.
    public var nitidezza: Float
    /// Luminosità media, 0...1.
    public var luce: Float
    /// Quota di pixel completamente neri o completamente bianchi.
    public var neri: Float
    public var bianchi: Float
    /// Differenza fra zone chiare e scure: una foto della tasca è quasi a zero.
    public var contrasto: Float
    public var firma: UInt64
}

public enum Pixel {
    /// `y` è la luminosità di ogni pixel, riga per riga.
    public static func misura(_ y: [UInt8], larghezza w: Int, altezza h: Int) -> MisurePixel? {
        guard w >= 32, h >= 32, y.count >= w * h else { return nil }
        return y.withUnsafeBufferPointer { p in
            var istogramma = [Int](repeating: 0, count: 256)
            for i in 0..<(w * h) { istogramma[Int(p[i])] += 1 }
            let n = Float(w * h)
            let media = istogramma.enumerated().reduce(Float(0)) { $0 + Float($1.offset * $1.element) } / n / 255
            let neri = Float(istogramma[0...6].reduce(0, +)) / n
            let bianchi = Float(istogramma[250...255].reduce(0, +)) / n
            func percentile(_ q: Float) -> Float {
                var somma = 0
                for (v, c) in istogramma.enumerated() { somma += c; if Float(somma) >= q * n { return Float(v) } }
                return 255
            }
            let contrasto = (percentile(0.95) - percentile(0.05)) / 255
            return MisurePixel(nitidezza: nitidezza(p, w, h), luce: media, neri: neri, bianchi: bianchi, contrasto: contrasto, firma: firma(p, w, h))
        }
    }

    /// Per ogni riquadro confronta quanto cambia la luce fra pixel vicini e fra pixel a distanza 4.
    /// Un bordo netto cambia tutto in un pixel (rapporto alto), uno sfocato cambia piano (rapporto basso).
    /// Orizzontale e verticale si giudicano a parte, perché il mosso rovina una direzione sola.
    private static func nitidezza(_ p: UnsafeBufferPointer<UInt8>, _ w: Int, _ h: Int) -> Float {
        let lato = max(16, min(w, h) / 10)
        var orizzontali: [(fine: Float, largo: Float)] = [], verticali: [(fine: Float, largo: Float)] = []
        var ry = 4
        while ry + lato + 4 <= h {
            var rx = 4
            while rx + lato + 4 <= w {
                var fineX = 0, fineY = 0, largoX = 0, largoY = 0
                // La misura larga copre anche il margine del riquadro: così un bordo al limite non sembra più netto di quello che è.
                for y in (ry - 2)..<(ry + lato + 2) {
                    let riga = y * w
                    let dentroY = y >= ry && y < ry + lato
                    for x in (rx - 2)..<(rx + lato + 2) {
                        let dentroX = x >= rx && x < rx + lato
                        if dentroY {
                            let l = Int(p[riga + x + 2]) - Int(p[riga + x - 2]); largoX += l * l
                            if dentroX { let d = Int(p[riga + x + 1]) - Int(p[riga + x]); fineX += d * d }
                        }
                        if dentroX {
                            let l = Int(p[riga + 2 * w + x]) - Int(p[riga - 2 * w + x]); largoY += l * l
                            if dentroY { let d = Int(p[riga + w + x]) - Int(p[riga + x]); fineY += d * d }
                        }
                    }
                }
                // Le zone piatte (cielo, muro) non dicono nulla sulla messa a fuoco.
                let minimo = 40 * lato * lato
                if largoX > minimo { orizzontali.append((Float(fineX), Float(largoX))) }
                if largoY > minimo { verticali.append((Float(fineY), Float(largoY))) }
                rx += lato
            }
            ry += lato
        }
        /// Solo la parte più nitida: in un ritratto lo sfondo sfocato non deve abbassare il voto.
        /// I riquadri con più contrasto pesano di più, perché su di loro la misura è più affidabile.
        func parteMigliore(_ v: [(fine: Float, largo: Float)]) -> Float? {
            guard v.count >= 3 else { return nil }
            let top = v.sorted { $0.fine * $1.largo > $1.fine * $0.largo }.prefix(max(3, v.count / 8))
            return top.reduce(0) { $0 + $1.fine } / top.reduce(0) { $0 + $1.largo }
        }
        let voto: Float
        switch (parteMigliore(orizzontali), parteMigliore(verticali)) {
        case let (a?, b?): voto = 0.8 * min(a, b) + 0.2 * max(a, b)
        case let (a?, nil), let (nil, a?): voto = a
        default: return 0
        }
        // Bordo perfetto: 0,25. Bordo sfumato su una decina di pixel: circa 0,07.
        return max(0, min(1, (voto - 0.075) / 0.155))
    }

    /// Firma a 64 bit (dHash): cambia pochissimo se la foto viene ricompressa o rimpicciolita.
    private static func firma(_ p: UnsafeBufferPointer<UInt8>, _ w: Int, _ h: Int) -> UInt64 {
        var celle = [Float](repeating: 0, count: 72)
        for r in 0..<8 {
            for c in 0..<9 {
                let x0 = c * w / 9, x1 = max(x0 + 1, (c + 1) * w / 9), y0 = r * h / 8, y1 = max(y0 + 1, (r + 1) * h / 8)
                var s = 0
                for y in y0..<y1 { for x in x0..<x1 { s += Int(p[y * w + x]) } }
                celle[r * 9 + c] = Float(s) / Float((x1 - x0) * (y1 - y0))
            }
        }
        var f: UInt64 = 0
        for r in 0..<8 { for c in 0..<8 where celle[r * 9 + c] > celle[r * 9 + c + 1] { f |= 1 << UInt64(r * 8 + c) } }
        return f
    }
}
