import CoreText
import SwiftUI

/// Il carattere di Largo: Anybody, variabile, da stretto a larghissimo. "Largo" è il nome che le fonderie italiane davano ai caratteri allargati.
/// Una parola prende tutta la riga che ha: se è lunga le lettere si stringono, se è corta si allargano. Sotto il dito cambiano forma mentre spingi.
enum Lettere {
    /// Altezza delle maiuscole rispetto al corpo.
    private static let maiuscola: CGFloat = 0.675
    private static let corpo: CGFloat = 1_000
    private static let passi: [CGFloat] = stride(from: 50, through: 150, by: 10).map { $0 }
    nonisolated(unsafe) private static let base: CTFontDescriptor? = {
        guard let u = Bundle.main.url(forResource: "Anybody", withExtension: "ttf") else { return nil }
        return (CTFontManagerCreateFontDescriptorsFromURL(u as CFURL) as? [CTFontDescriptor])?.first
    }()

    /// Una parola già tracciata: maiuscole alte 1, bordo sinistro a 0, linea di base a 0, y verso il basso.
    private final class Sagoma { let traccia: CGPath, larga: CGFloat; init(_ t: CGPath, _ l: CGFloat) { traccia = t; larga = l } }
    nonisolated(unsafe) private static let pronte: NSCache<NSString, Sagoma> = { let c = NSCache<NSString, Sagoma>(); c.countLimit = 3_000; return c }()

    /// Le lettere strette sono un po' più leggere, altrimenti si impastano.
    private static func peso(_ w: CGFloat) -> CGFloat { w < 100 ? 740 + (w - 50) * 3.2 : 900 }

    private static func sagoma(_ testo: String, _ w: CGFloat) -> Sagoma {
        let chiave = "\(Int((w * 2).rounded()))|\(testo)" as NSString
        if let s = pronte.object(forKey: chiave) { return s }
        let w = (w * 2).rounded() / 2
        // Gli assi si chiamano con il numero che hanno nel file: "wdth" e "wght".
        let assi: [NSNumber: NSNumber] = [0x7764_7468: NSNumber(value: Double(w)), 0x7767_6874: NSNumber(value: Double(peso(w)))]
        let d = base.map { CTFontDescriptorCreateCopyWithAttributes($0, [kCTFontVariationAttribute: assi] as CFDictionary) }
        let f = d.map { CTFontCreateWithFontDescriptor($0, corpo, nil) } ?? CTFontCreateUIFontForLanguage(.system, corpo, nil)!
        let riga = CTLineCreateWithAttributedString(NSAttributedString(string: testo, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): f]))
        let tutto = CGMutablePath(), k = 1 / (corpo * maiuscola)
        for r in (CTLineGetGlyphRuns(riga) as? [CTRun]) ?? [] {
            let n = CTRunGetGlyphCount(r)
            var segni = [CGGlyph](repeating: 0, count: n), dove = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(r, CFRange(), &segni); CTRunGetPositions(r, CFRange(), &dove)
            // Un segno che manca nel carattere arriva da un altro: si disegna con il suo.
            let suo = (CTRunGetAttributes(r) as NSDictionary)[kCTFontAttributeName as String].map { $0 as! CTFont } ?? f
            for i in 0..<n { if let p = CTFontCreatePathForGlyph(suo, segni[i], nil) { tutto.addPath(p, transform: CGAffineTransform(translationX: dove[i].x, y: dove[i].y)) } }
        }
        let b = tutto.boundingBoxOfPath
        var t = CGAffineTransform(scaleX: k, y: -k).translatedBy(x: b.isNull ? 0 : -b.minX, y: 0)
        let s = Sagoma(tutto.copy(using: &t) ?? tutto, b.isNull ? 0 : b.width * k)
        pronte.setObject(s, forKey: chiave)
        return s
    }

    /// Quanto è larga la parola, in altezze di maiuscola, al minimo e al massimo della sua estensione.
    static func estremi(_ testo: String) -> (stretta: CGFloat, larga: CGFloat) { (sagoma(testo, 50).larga, sagoma(testo, 150).larga) }

    static func maiuscole(_ t: String) -> String { t.uppercased(with: Locale(identifier: "it_IT")) }
    /// Quanto è larga una parola già maiuscola in quella forma, in altezze di maiuscola.
    static func larga(_ testo: String, _ forma: CGFloat) -> CGFloat { sagoma(testo, forma).larga }
    /// Quanto deve essere alta una parola per prendersi la riga da un capo all'altro. Di solito è l'altezza chiesta: scende solo se la parola è lunghissima, sale solo se è cortissima.
    static func altezza(_ testo: String, entro: CGFloat, alta: CGFloat) -> CGFloat {
        let e = estremi(testo)
        return min(alta * 1.55, max(min(alta, entro / max(0.01, e.stretta)), entro / max(0.01, e.larga)))
    }

    /// La parola che riempie esattamente la larghezza data. Oltre il più largo si tende appena.
    static func traccia(_ testo: String, in r: CGRect) -> Path {
        guard r.width > 0.5, r.height > 0.5, !testo.isEmpty else { return Path() }
        let n = r.width / r.height
        var w: CGFloat = 50
        if n >= sagoma(testo, 150).larga { w = 150 } else if n > sagoma(testo, 50).larga {
            for j in 1..<passi.count {
                let a = sagoma(testo, passi[j - 1]).larga, b = sagoma(testo, passi[j]).larga
                if n <= b { w = passi[j - 1] + 10 * (n - a) / max(0.0001, b - a); break }
            }
        }
        let s = sagoma(testo, w)
        guard s.larga > 0 else { return Path() }
        let k = min(n / s.larga, w >= 150 ? 1.06 : .greatestFiniteMagnitude)
        var t = CGAffineTransform(translationX: r.minX, y: r.maxY).scaledBy(x: r.height * k, y: r.height)
        return Path(s.traccia.copy(using: &t) ?? s.traccia)
    }
}

/// Una parola come forma: riempie il rettangolo che riceve, dalla linea di base alla cima delle maiuscole. Cambiando la larghezza cambia il disegno delle lettere.
struct Parola: Shape {
    var testo: String
    init(_ testo: String) { self.testo = Lettere.maiuscole(testo) }
    nonisolated func path(in r: CGRect) -> Path { Lettere.traccia(testo, in: r) }
}

/// I colori dell'app, tutti qui: carta, inchiostro e il rosso di quello che se ne va.
extension Color {
    private static func c(_ x: UInt32) -> UIColor { UIColor(red: CGFloat(x >> 16 & 255) / 255, green: CGFloat(x >> 8 & 255) / 255, blue: CGFloat(x & 255) / 255, alpha: 1) }
    private static func doppio(_ chiaro: UInt32, _ scuro: UInt32) -> Color { Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? c(scuro) : c(chiaro) }) }
    /// La carta da zucchero delle vecchie drogherie: è lo spazio libero, e si vede dove non c'è più niente.
    static let carta = doppio(0xA9C6DE, 0x101214)
    static let inchiostro = doppio(0x101214, 0xA9C6DE)
    /// Le lastre: d'inchiostro sulla carta, di carta sul buio. Devono staccare in tutti e due i casi.
    static let lastra = doppio(0x101214, 0xA9C6DE)
    static let sullaLastra = doppio(0xA9C6DE, 0x101214)
    /// Una lastra che non è quella principale, e i tasti dentro la pagina.
    static let lastraDue = doppio(0x8DB0CC, 0x2B343D)
    static let sullaLastraDue = doppio(0x101214, 0xA9C6DE)
    /// Quello che occupa posto ma non sono foto, nella barra dello spazio.
    static let altro = doppio(0x50697F, 0x5C7F9C)
    /// Il fondo su cui poggia una foto che non riempie il suo posto.
    static let vassoio = doppio(0x98B8D2, 0x1C2228)
    /// Le scritte sopra una foto: sempre chiare su scuro, qualunque sia il tema.
    static let notte = Color(uiColor: c(0x101214)), alba = Color(uiColor: c(0xA9C6DE))
    /// Solo per eliminare: la lastra e il segno di quello che se ne va.
    static let via = Color(uiColor: c(0xC41B13))
}
