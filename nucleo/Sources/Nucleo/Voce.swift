import Foundation

/// Un elemento della libreria, ridotto a ciò che serve per ragionarci sopra.
public struct Voce: Identifiable, Hashable, Sendable {
    public struct Tratti: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let video = Tratti(rawValue: 1 << 0)
        public static let screenshot = Tratti(rawValue: 1 << 1)
        public static let registrazioneSchermo = Tratti(rawValue: 1 << 2)
        public static let live = Tratti(rawValue: 1 << 3)
        public static let raffica = Tratti(rawValue: 1 << 4)
        public static let selfie = Tratti(rawValue: 1 << 5)
        public static let raw = Tratti(rawValue: 1 << 6)
        public static let panorama = Tratti(rawValue: 1 << 7)
        public static let ritratto = Tratti(rawValue: 1 << 8)
        public static let rallenty = Tratti(rawValue: 1 << 9)
        public static let preferita = Tratti(rawValue: 1 << 10)
        public static let modificata = Tratti(rawValue: 1 << 11)
        /// Salvata da una chat o dal web: niente dati della fotocamera nel nome del file.
        public static let ricevuta = Tratti(rawValue: 1 << 12)
        public static let timelapse = Tratti(rawValue: 1 << 13)
        /// Scatto interno di una raffica: non compare da solo, ma solo nel suo gruppo.
        public static let interna = Tratti(rawValue: 1 << 14)
    }

    public var id: String
    public var data: Date?
    public var tratti: Tratti
    public var larghezza: Int
    public var altezza: Int
    public var durata: Double
    public var latitudine: Double?
    public var longitudine: Double?
    public var raffica: String?
    /// Peso misurato, se lo si conosce già.
    public var byte: Int64?
    /// Quota occupata dal filmato di una Live Photo.
    public var movimento: Int64 = 0

    public init(id: String, data: Date? = nil, tratti: Tratti = [], larghezza: Int = 4032, altezza: Int = 3024, durata: Double = 0,
                latitudine: Double? = nil, longitudine: Double? = nil, raffica: String? = nil, byte: Int64? = nil) {
        self.id = id; self.data = data; self.tratti = tratti; self.larghezza = larghezza; self.altezza = altezza
        self.durata = durata; self.latitudine = latitudine; self.longitudine = longitudine; self.raffica = raffica; self.byte = byte
    }

    public var video: Bool { tratti.contains(.video) }
    public var preferita: Bool { tratti.contains(.preferita) }
    /// Preferite e foto ritoccate: ci hai già messo mano, quindi l'app non le propone mai da eliminare.
    public var protetta: Bool { !tratti.isDisjoint(with: [.preferita, .modificata]) }
    public var pixel: Int { larghezza * altezza }

    /// Peso misurato oppure una stima ragionevole, da mostrare sempre con "circa".
    public var peso: Int64 { byte ?? byteStimati }

    public var byteStimati: Int64 {
        let px = Double(pixel)
        if video {
            // Bit al secondo tipici dell'HEVC di iPhone, in proporzione ai pixel.
            let mbit = tratti.contains(.registrazioneSchermo) ? 6.0 : max(4, 24 * px / 8_294_400)
            let ritmo = tratti.contains(.rallenty) ? 4.0 : 1.0
            return Int64(durata * mbit * ritmo * 1_000_000 / 8)
        }
        if tratti.contains(.raw) { return Int64(px * 1.6) }
        if tratti.contains(.screenshot) { return Int64(px * 0.45) }
        return Int64(px * 0.16) + (tratti.contains(.live) ? 2_600_000 : 0)
    }
}
