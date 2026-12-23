import Foundation
@testable import Nucleo

let roma: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 3600)!; return c }()
func giorno(_ a: Int, _ m: Int, _ g: Int, _ h: Int = 12, _ min: Int = 0, _ s: Int = 0) -> Date {
    roma.date(from: DateComponents(year: a, month: m, day: g, hour: h, minute: min, second: s))!
}
func fileTemporaneo() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("nucleo-\(UUID().uuidString).lrg") }

/// Vettori finti con una somiglianza scelta: mescola una base comune con rumore indipendente.
func vettore(_ base: UInt64, rumore: Double = 0, seme: UInt64 = 0, lati: Int = 768) -> [Float] {
    func gauss(_ c: inout Caso) -> Double { (-2 * log(Double.random(in: 1e-12..<1, using: &c))).squareRoot() * cos(2 * .pi * Double.random(in: 0..<1, using: &c)) }
    var a = Caso(seme: base &* 7919), b = Caso(seme: seme &* 104_729 &+ base)
    return (0..<lati).map { _ in Float(gauss(&a) * (1 - rumore * rumore).squareRoot() + gauss(&b) * rumore) }
}
func analisi(_ base: UInt64, rumore: Double = 0, seme: UInt64 = 0, _ f: (inout Analisi) -> Void = { _ in }) -> Analisi {
    var a = Analisi(modifica: giorno(2026, 1, 1))
    a.impronta = Impronta(originale: vettore(base, rumore: rumore, seme: seme))
    a.firma = base &* 0x9E37_79B9_7F4A_7C15
    a.nitidezza = 0.7
    f(&a)
    return a
}
