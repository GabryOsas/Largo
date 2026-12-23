import SwiftUI
import Nucleo

/// Gli screenshot divisi per quello che c'è scritto. In cima quelli che hanno già fatto il loro dovere.
struct SchermataSchermate: View {
    @Environment(Libreria.self) private var libreria

    var body: some View {
        GrigliaScelta(sezioni: sezioni, mazzo: .categoria(.screenshot), etichetta: etichetta) { EmptyView() }
            .navigationTitle("Screenshot").navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
    }

    private var sezioni: [Sezione] {
        let voci = libreria.inventario[.screenshot].voci
        let scaduti = voci.filter { libreria.scaduto($0) }, vivi = voci.filter { !libreria.scaduto($0) }
        let g = Dictionary(grouping: vivi) { libreria.appunto($0)?.tipo ?? .altro }
        var s: [Sezione] = []
        if !scaduti.isEmpty { s.append(Sezione(titolo: "Non servono più", sotto: spiega(scaduti), voci: scaduti)) }
        for t in Appunto.Tipo.allCases where t != .altro { if let v = g[t] { s.append(Sezione(titolo: t.titolo, voci: v)) } }
        if let altri = g[.altro] {
            // Senza niente di riconosciuto restano le date, che almeno aiutano a orientarsi.
            if s.isEmpty { s = libreria.perMese(altri) } else { s.append(Sezione(titolo: Appunto.Tipo.altro.titolo, voci: altri)) }
        }
        return s
    }

    /// Il motivo, detto con quello che c'è davvero.
    private func spiega(_ v: [String]) -> String {
        let nomi: [Appunto.Tipo: String] = [.codice: "codici usati", .biglietto: "biglietti passati", .offerta: "offerte finite", .spedizione: "pacchi arrivati", .percorso: "vecchi percorsi"]
        let presenti = Set(v.compactMap { libreria.appunto($0)?.tipo }), p = [Appunto.Tipo.codice, .biglietto, .offerta, .spedizione, .percorso].filter(presenti.contains).compactMap { nomi[$0] }
        let t = p.count > 1 ? p.dropLast().joined(separator: ", ") + " e " + p.last! : p.first ?? ""
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    private func etichetta(_ id: String) -> String? {
        guard let a = libreria.appunto(id), a.scaduto(Date()), let s = a.scadenza else { return nil }
        // La scadenza scatta il giorno dopo la data scritta.
        let g = s.addingTimeInterval(-3_600).formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "it_IT")))
        return switch a.tipo { case .codice: "Codice"; case .biglietto: g; case .offerta: "Fino al \(g)"; case .spedizione: "Pacco"; case .percorso: "Percorso"; default: nil }
    }
}
