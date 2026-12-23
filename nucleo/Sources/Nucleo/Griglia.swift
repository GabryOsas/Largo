import Foundation

/// L'immagine ridotta a celle di colore medio, abbastanza fitte da distinguere due righe di testo.
/// Risponde a una domanda sola: è proprio la stessa immagine? Resiste a compressione e ridimensionamento, non a ritagli o contenuti diversi.
public struct Griglia: Sendable, Equatable {
    public static let colonne = 96
    public let righe: Int
    /// Rosso, verde e blu di ogni cella, riga per riga.
    public let celle: [UInt8]

    public static func righe(larghezza: Int, altezza: Int) -> Int { max(8, min(400, Int((Double(colonne) * Double(altezza) / Double(max(1, larghezza))).rounded()))) }

    public init?(celle: [UInt8], righe: Int) {
        guard righe > 0, celle.count == righe * Self.colonne * 3 else { return nil }
        self.celle = celle; self.righe = righe
    }

    /// `schermata`: la striscia in alto con ora e batteria cambia sempre e non conta.
    public func stessa(_ altra: Griglia, schermata: Bool) -> Bool {
        // Le proporzioni devono coincidere; una riga di scarto viene dagli arrotondamenti.
        guard abs(righe - altra.righe) <= 1 else { return false }
        let n = min(righe, altra.righe), da = schermata ? n / 20 : 0
        var diverse = 0, scarto = 0, viste = 0
        for r in da..<n { for c in 0..<Self.colonne {
            let i = (r * Self.colonne + c) * 3
            let d = max(abs(Int(celle[i]) - Int(altra.celle[i])), abs(Int(celle[i + 1]) - Int(altra.celle[i + 1])), abs(Int(celle[i + 2]) - Int(altra.celle[i + 2])))
            viste += 1; scarto += d
            if d > 24 { diverse += 1 }
        } }
        guard viste > 0 else { return false }
        // Bastano poche celle diverse per un messaggio in più o una parola cambiata.
        return diverse * 1_000 <= viste && Double(scarto) / Double(viste) < 5
    }
}
