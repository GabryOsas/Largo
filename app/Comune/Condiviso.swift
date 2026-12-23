import Foundation

/// Dati passati al widget: foto dei prossimi giorni e serie. La cartella è comune ad app e widget.
struct DatiWidget: Codable {
    struct Giorno: Codable {
        /// Inizio del giorno a cui si riferisce.
        var data: Date
        var quante: Int
        var anni: Int
        /// Nome del file nella cartella comune.
        var foto: String?
        /// Anno della foto mostrata.
        var anno: Int?
    }
    var giorni: [Giorno] = []
    var serie = 0
    var fattoIl: Date?

    /// iloader rinomina l'app con il codice della squadra: il gruppo si ricava dal nome vero, non da uno fisso.
    static var gruppo: String {
        var id = Bundle.main.bundleIdentifier ?? "com.gabryosas.largo"
        if id.hasSuffix(".widget") { id.removeLast(7) }
        return "group." + id
    }
    static var cartella: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: gruppo) }
    static func leggi() -> DatiWidget? {
        guard let u = cartella?.appendingPathComponent("widget.json"), let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(DatiWidget.self, from: d)
    }
    func scrivi() {
        guard let u = Self.cartella?.appendingPathComponent("widget.json"), let d = try? JSONEncoder().encode(self) else { return }
        try? d.write(to: u, options: .atomic)
    }
}
