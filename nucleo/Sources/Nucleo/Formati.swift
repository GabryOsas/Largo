import Foundation

public enum Formati {
    /// Come nelle Impostazioni di iPhone: base 1000, virgola italiana, un decimale solo quando serve.
    public static func byte(_ b: Int64) -> String {
        let n = Double(max(0, b))
        func f(_ x: Double, _ d: Int) -> String {
            var s = String(format: "%.\(d)f", x)
            if d > 0, s.hasSuffix("0") { s.removeLast(2) }
            return s.replacingOccurrences(of: ".", with: ",")
        }
        if n < 999.5 { return "\(Int(n)) byte" }
        if n < 999_500 { return f(n / 1e3, 0) + " KB" }
        if n < 9.95e6 { return f(n / 1e6, 1) + " MB" }
        if n < 999.5e6 { return f(n / 1e6, 0) + " MB" }
        if n < 99.95e9 { return f(n / 1e9, 1) + " GB" }
        if n < 999.5e9 { return f(n / 1e9, 0) + " GB" }
        return f(n / 1e12, 1) + " TB"
    }

    public static func numero(_ n: Int) -> String {
        let s = String(abs(n))
        var r = ""
        for (i, c) in s.reversed().enumerated() {
            // In italiano il punto si usa da cinque cifre in su.
            if i > 0, i % 3 == 0, s.count > 4 { r.append(".") }
            r.append(c)
        }
        return (n < 0 ? "-" : "") + String(r.reversed())
    }

    public static func quanti(_ n: Int, _ uno: String, _ molti: String) -> String { "\(numero(n)) \(n == 1 ? uno : molti)" }

    /// "31 foto", "2 video", "31 foto e 2 video".
    public static func elementi(foto: Int, video: Int) -> String {
        switch (foto, video) {
        case (_, 0): "\(numero(foto)) foto"
        case (0, _): "\(numero(video)) video"
        default: "\(numero(foto)) foto e \(numero(video)) video"
        }
    }

    public static func durata(_ s: Double) -> String {
        let t = Int(max(0, s).rounded())
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }

    public static let mesi = ["Gennaio", "Febbraio", "Marzo", "Aprile", "Maggio", "Giugno", "Luglio", "Agosto", "Settembre", "Ottobre", "Novembre", "Dicembre"]
    public static func mese(_ m: Int) -> String { (1...12).contains(m) ? mesi[m - 1] : "" }
}
