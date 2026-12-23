import Foundation

/// Registro su disco a cui si aggiunge soltanto. Ogni riga ha lunghezza e CRC: se l'app viene chiusa
/// a metà di una scrittura, alla riapertura si scarta solo la coda rovinata.
public final class Registro {
    public let url: URL
    private var mano: FileHandle?
    private static let firma: [UInt8] = [0x4C, 0x52, 0x47, 0x31] // "LRG1"

    public init(url: URL) { self.url = url }
    deinit { try? mano?.close() }

    /// Legge tutte le righe integre e accorcia il file se la coda è rovinata.
    public func leggi() -> [Data] {
        guard let dati = try? Data(contentsOf: url), dati.count >= 4 else { return [] }
        return dati.withUnsafeBytes { (p: UnsafeRawBufferPointer) -> [Data] in
            guard Array(p[0..<4]) == Self.firma else {
                // Non è un nostro file: lo si mette da parte invece di sovrascriverlo.
                let copia = url.appendingPathExtension("illeggibile")
                try? FileManager.default.removeItem(at: copia)
                try? FileManager.default.moveItem(at: url, to: copia)
                return []
            }
            var righe: [Data] = []
            var i = 4
            while i + 8 <= p.count {
                let n = Int(p.loadUnaligned(fromByteOffset: i, as: UInt32.self).littleEndian)
                let crc = p.loadUnaligned(fromByteOffset: i + 4, as: UInt32.self).littleEndian
                guard n > 0, n <= p.count - i - 8 else { break }
                let corpo = UnsafeRawBufferPointer(rebasing: p[(i + 8)..<(i + 8 + n)])
                guard CRC32.calcola(corpo) == crc else { break }
                righe.append(Data(corpo))
                i += 8 + n
            }
            if i < p.count { tronca(a: i) }
            return righe
        }
    }

    public func aggiungi(_ righe: [Data]) throws {
        guard !righe.isEmpty else { return }
        let m = try apri()
        var blocco = Data()
        for r in righe where !r.isEmpty { Self.accoda(r, a: &blocco) }
        try m.write(contentsOf: blocco)
    }

    public func aggiungi(_ riga: Data) throws { try aggiungi([riga]) }

    /// Riscrive il registro da capo, in un file nuovo che prende il posto del vecchio solo alla fine.
    public func riscrivi(_ righe: [Data]) throws {
        try mano?.close(); mano = nil
        var tutto = Data(Self.firma)
        for r in righe where !r.isEmpty { Self.accoda(r, a: &tutto) }
        try creaCartella()
        try tutto.write(to: url, options: .atomic)
    }

    private static func accoda(_ r: Data, a blocco: inout Data) {
        var n = UInt32(r.count).littleEndian
        var c = r.withUnsafeBytes { CRC32.calcola($0) }.littleEndian
        withUnsafeBytes(of: &n) { blocco.append(contentsOf: $0) }
        withUnsafeBytes(of: &c) { blocco.append(contentsOf: $0) }
        blocco.append(r)
    }

    private func creaCartella() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    private func apri() throws -> FileHandle {
        if let mano { return mano }
        try creaCartella()
        let lunghezza = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        if lunghezza < 4 { try Data(Self.firma).write(to: url, options: .atomic) }
        let m = try FileHandle(forWritingTo: url)
        try m.seekToEnd()
        mano = m
        return m
    }

    private func tronca(a n: Int) {
        try? mano?.close(); mano = nil
        guard let m = try? FileHandle(forWritingTo: url) else { return }
        try? m.truncate(atOffset: UInt64(n))
        try? m.close()
    }
}

public enum CRC32 {
    private static let tavola: [UInt32] = (0..<256).map { i in
        (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }
    public static func calcola(_ p: UnsafeRawBufferPointer) -> UInt32 {
        tavola.withUnsafeBufferPointer { t in
            var c: UInt32 = 0xFFFF_FFFF
            for b in p { c = t[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
            return c ^ 0xFFFF_FFFF
        }
    }
}

/// Scrittura e lettura compatta di valori in sequenza.
public struct Scrittore {
    public private(set) var dati = Data()
    public init() {}
    public mutating func intero<T: FixedWidthInteger>(_ v: T) {
        var x = v.littleEndian
        withUnsafeBytes(of: &x) { dati.append(contentsOf: $0) }
    }
    public mutating func reale(_ v: Float) { intero(v.bitPattern) }
    public mutating func reale(_ v: Double) { intero(v.bitPattern) }
    public mutating func testo(_ s: String) {
        let u = Array(s.utf8.prefix(Int(UInt16.max)))
        intero(UInt16(u.count)); dati.append(contentsOf: u)
    }
    public mutating func byte(_ b: [Int8]) {
        intero(UInt16(b.count))
        b.withUnsafeBytes { dati.append(contentsOf: $0) }
    }
}

public struct Lettore {
    private let dati: Data
    private var i: Int
    public init(_ d: Data) { dati = d; i = d.startIndex }
    public mutating func intero<T: FixedWidthInteger>(_: T.Type = T.self) -> T? {
        let n = MemoryLayout<T>.size
        guard i + n <= dati.endIndex else { return nil }
        let v = dati[i..<(i + n)].withUnsafeBytes { $0.loadUnaligned(as: T.self) }
        i += n
        return T(littleEndian: v)
    }
    public mutating func float() -> Float? { intero(UInt32.self).map(Float.init(bitPattern:)) }
    public mutating func double() -> Double? { intero(UInt64.self).map(Double.init(bitPattern:)) }
    public mutating func testo() -> String? {
        guard let n = intero(UInt16.self), i + Int(n) <= dati.endIndex else { return nil }
        defer { i += Int(n) }
        return String(decoding: dati[i..<(i + Int(n))], as: UTF8.self)
    }
    public mutating func byte() -> [Int8]? {
        guard let n = intero(UInt16.self), i + Int(n) <= dati.endIndex else { return nil }
        defer { i += Int(n) }
        return dati[i..<(i + Int(n))].map { Int8(bitPattern: $0) }
    }
}
