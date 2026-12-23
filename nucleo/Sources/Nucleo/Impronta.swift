import Foundation

/// L'impronta visiva di Vision compressa in 256 byte. La compressione è una proiezione casuale fissa:
/// conserva gli angoli fra vettori, quindi le somiglianze restano le stesse con un errore di circa un centesimo.
public struct Impronta: Hashable, Sendable {
    public static let lati = 256
    public let v: [Int8]

    public init?(v: [Int8]) {
        guard v.count == Self.lati else { return nil }
        self.v = v
    }

    public init?(originale x: [Float]) {
        guard x.count >= 32 else { return nil }
        let matrice = Proiezione.per(x.count)
        var y = [Float](repeating: 0, count: Self.lati)
        for r in 0..<Self.lati {
            var s: Float = 0
            let base = r * x.count
            matrice.withUnsafeBufferPointer { m in
                x.withUnsafeBufferPointer { q in
                    for i in 0..<q.count { s += m[base + i] * q[i] }
                }
            }
            y[r] = s
        }
        let norma = y.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard norma > 1e-6, norma.isFinite else { return nil }
        // Un vettore di 256 numeri normalizzato ha componenti attorno a 0,06: la scala usa bene gli 8 bit.
        v = y.map { Int8(max(-127, min(127, ($0 / norma * Self.scala).rounded()))) }
    }

    static let scala: Float = 400

    /// Coseno dell'angolo: 1 = identiche, attorno a 0 = niente in comune.
    public func somiglianza(_ altra: Impronta) -> Float {
        let a = Self.prodotto(v, altra.v), b = Self.prodotto(v, v), c = Self.prodotto(altra.v, altra.v)
        guard b > 0, c > 0 else { return 0 }
        return Float(a) / (Float(b).squareRoot() * Float(c).squareRoot())
    }

    @inline(__always) static func prodotto(_ a: [Int8], _ b: [Int8]) -> Int32 {
        a.withUnsafeBufferPointer { p in b.withUnsafeBufferPointer { q in prodotto(p.baseAddress!, q.baseAddress!) } }
    }

    @inline(__always) static func prodotto(_ a: UnsafePointer<Int8>, _ b: UnsafePointer<Int8>) -> Int32 {
        var tot = SIMD16<Int32>(repeating: 0)
        var i = 0
        while i < lati {
            let x = UnsafeRawPointer(a + i).loadUnaligned(as: SIMD16<Int8>.self)
            let y = UnsafeRawPointer(b + i).loadUnaligned(as: SIMD16<Int8>.self)
            tot &+= SIMD16<Int32>(truncatingIfNeeded: SIMD16<Int16>(truncatingIfNeeded: x) &* SIMD16<Int16>(truncatingIfNeeded: y))
            i += 16
        }
        return tot.wrappedSum()
    }
}

/// Matrici ±1 generate da un seme fisso, così l'impronta di oggi si può confrontare con quella di un anno fa.
enum Proiezione {
    private static let blocco = NSLock()
    nonisolated(unsafe) private static var pronte: [Int: [Float]] = [:]
    static func per(_ n: Int) -> [Float] {
        blocco.lock(); defer { blocco.unlock() }
        if let m = pronte[n] { return m }
        var caso = Caso(seme: 0x1A26_0000 + UInt64(n))
        var m = [Float](); m.reserveCapacity(n * Impronta.lati)
        var bit: UInt64 = 0
        for i in 0..<(n * Impronta.lati) {
            if i % 64 == 0 { bit = caso.next() }
            m.append(bit & 1 == 1 ? 1 : -1)
            bit >>= 1
        }
        pronte[n] = m
        return m
    }
}

/// Generatore ripetibile (SplitMix64).
public struct Caso: RandomNumberGenerator, Sendable {
    private var s: UInt64
    public init(seme: UInt64) { s = seme }
    public mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
