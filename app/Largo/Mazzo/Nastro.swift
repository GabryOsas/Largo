import SwiftUI
import Nucleo

/// Le foto del mazzo stanno in fila, come su un nastro: spingendo quella in vista, la foto dopo la segue. Finché c'è il dito, sulla foto è scritto che cosa le succede.
@MainActor @Observable final class Nastro {
    enum Asse { case lato, su }
    /// La foto appena decisa (o quella che torna in fila annullando) finché non è uscita del tutto. `lato`: 1 se sta a destra o sotto, -1 se a sinistra o sopra.
    struct Coda { var id: String, scelta: Scelta, lato: CGFloat; var dito = false }

    let x = Molla(0), y = Molla(0), quota = Molla(0.5, rigida: 320, freno: 28)
    private(set) var asse = Asse.lato
    private(set) var coda: Coda?
    @ObservationIgnored private var presa = CGPoint.zero
    @ObservationIgnored private var scelto = false
    /// La mossa viene dal dito, non da un tasto.
    private(set) var dito = false

    init() { for m in [x, y] { m.ferma = { [weak self] in guard let self, abs(x.x) < 1, abs(y.x) < 1 else { return }; coda = nil } } }

    private static let varco: CGFloat = 16
    private func passo(_ s: CGSize) -> CGFloat { (asse == .lato ? s.width : s.height) + Self.varco }
    private static func daChe(_ s: Scelta) -> CGFloat { s == .tieni ? -1 : 1 }

    // MARK: Il dito

    func prendi() {
        dito = true
        presa = CGPoint(x: x.x, y: y.x); scelto = abs(x.x) > 60 || abs(y.x) > 60
        if abs(x.x) > 60 { asse = .lato } else if abs(y.x) > 60 { asse = .su }
        // Quasi arrivata: la foto di prima è andata, e il nuovo gesto vale per questa.
        if !scelto { coda = nil; presa = .zero }
    }

    func segui(_ t: CGSize, _ s: CGSize) {
        if !scelto { asse = t.height < 0 && abs(t.height) > abs(t.width) * 1.3 ? .su : .lato; scelto = true }
        if asse == .lato {
            y.posa(0); x.posa(presa.x + t.width)
            if coda == nil { quota.posa(min(0.86, max(0.14, 0.5 - x.x / s.width * 0.9))) }
        } else { x.posa(0); y.posa(min(presa.y + t.height, presa.y > 0 ? .infinity : 0)) }
    }

    /// Conta dove la foto andrebbe a finire, non solo dove è: basta un colpetto deciso. Sotto i 40 punti è un tocco incerto e non decide mai.
    func lascia(_ v: CGSize, _ s: CGSize) -> Scelta? {
        if asse == .su { return y.x < -60 && y.x + v.height * 0.12 < -150 ? .dopo : nil }
        let f = x.x + v.width * 0.12
        guard abs(x.x) > 40, abs(f) > s.width * 0.28, f * x.x > 0 else { return nil }
        // Sta tirando indietro la foto di prima, non spingendo questa.
        if let c = coda, c.lato == (x.x < 0 ? 1 : -1) { return nil }
        return f < 0 ? .elimina : .tieni
    }

    func torna(_ v: CGSize = .zero, fermo: Bool) { dito = false; quota.va(0.5, subito: fermo); if asse == .lato { x.va(0, spinta: v.width, subito: fermo) } else { y.va(0, spinta: v.height, subito: fermo) } }

    // MARK: Le scelte

    /// `id` è la foto che se ne va: quella dopo è già al suo posto in fila, e il nastro scorre finché non è in vista.
    func avanza(_ id: String, _ scelta: Scelta, _ v: CGSize = .zero, _ s: CGSize, fermo: Bool) {
        asse = scelta == .dopo ? .su : .lato
        let da = Self.daChe(scelta), m = asse == .lato ? x : y
        (asse == .lato ? y : x).posa(0)
        coda = Coda(id: id, scelta: scelta, lato: -da, dito: dito); dito = false
        m.posa(m.x + da * passo(s)); m.va(0, spinta: asse == .lato ? v.width : v.height, subito: fermo)
        guard !fermo else { quota.posa(0.5); return }
        quota.va(scelta == .elimina ? 0.62 : scelta == .tieni ? 0.38 : 0.5)
        Task { try? await Task.sleep(for: .milliseconds(130)); quota.va(0.5) }
    }

    /// Annullando il nastro scorre al contrario: `id` è la foto che torna in attesa.
    func indietro(_ id: String, _ scelta: Scelta, _ s: CGSize, fermo: Bool) {
        asse = scelta == .dopo ? .su : .lato
        let da = Self.daChe(scelta), m = asse == .lato ? x : y
        (asse == .lato ? y : x).posa(0)
        coda = Coda(id: id, scelta: scelta, lato: da); dito = false
        m.posa(m.x - da * passo(s)); m.va(0, subito: fermo)
    }

    func riparti() { coda = nil; dito = false; x.posa(0); y.posa(0); quota.posa(0.5) }

    // MARK: Che cosa si vede

    struct Vista { var vicina: String?; var dove: CGSize }

    /// La foto accanto a quella in vista, e dove sta.
    func accanto(_ prossima: String?, _ s: CGSize) -> Vista? {
        let p = asse == .lato ? x.x : y.x
        guard abs(p) > 0.5 else { return nil }
        let lato: CGFloat = p < 0 ? 1 : -1, q = p + lato * passo(s)
        return Vista(vicina: coda?.lato == lato ? coda?.id : prossima, dove: asse == .lato ? CGSize(width: q, height: 0) : CGSize(width: 0, height: q))
    }

    /// Che cosa sta per succedere a questa foto, e quanto manca perché succeda. Con i tasti non serve: lo dicono loro.
    func destino(_ id: String, inVista: Bool, _ s: CGSize) -> (scelta: Scelta, quanto: Double)? {
        if let c = coda, c.id == id { return c.dito ? (c.scelta, 1) : nil }
        guard inVista, dito, coda == nil else { return nil }
        let p = asse == .lato ? x.x : y.x
        guard abs(p) > 6 else { return nil }
        return (asse == .su ? .dopo : p < 0 ? .elimina : .tieni, min(1, Double(abs(p) / (asse == .lato ? s.width * 0.28 : 150))))
    }
}

/// Finché il dito spinge, nell'angolo che resta in vista è scritto che cosa succede lasciando.
struct Destino: View {
    var scelta: Scelta
    var quanto: Double
    var via = "Elimina"
    var body: some View {
        Nome(scelta == .elimina ? via : scelta == .tieni ? "Tieni" : "Dopo", alta: 20, colore: scelta == .elimina ? .white : .alba)
            .padding(.horizontal, 14).padding(.vertical, 13).background(scelta == .elimina ? Color.via : .notte, in: .rect(cornerRadius: Misure.angoloTasto)).opacity(quanto).padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: scelta == .elimina ? .topTrailing : scelta == .tieni ? .topLeading : .bottom).allowsHitTesting(false).accessibilityHidden(true)
    }
}
