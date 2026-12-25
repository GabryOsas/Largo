import SwiftUI
import Nucleo

/// Le carte stanno una sull'altra. Quella in cima segue il dito e si inclina; lasciandola esce di lato e quella sotto sale al suo posto. Intanto la lastra che stai scegliendo si allarga.
@MainActor @Observable final class Nastro {
    enum Asse { case lato, su }
    /// Una carta già decisa, finché non è uscita dallo schermo. Ognuna ha la sua molla: decidendo in fretta escono una dietro l'altra.
    @MainActor final class Uscita { let id: String, x: Molla, y: Molla; init(_ id: String, _ a: CGFloat, _ b: CGFloat) { self.id = id; x = Molla(a, rigida: 210, freno: 27); y = Molla(b, rigida: 210, freno: 27) } }

    let x = Molla(0, rigida: 280, freno: 28), y = Molla(0, rigida: 280, freno: 28)
    /// Da -1, tutta elimina, a 1, tutta tieni.
    let quota = Molla(0, rigida: 320, freno: 30)
    /// Quanto manca alle carte sotto per arrivare al loro nuovo posto: -1 appena decisa quella in cima, 0 ferme.
    private let salita = Molla(0, rigida: 260, freno: 27)
    private(set) var asse = Asse.lato
    private(set) var uscite: [Uscita] = []
    /// La mossa viene dal dito, non da un tasto.
    private(set) var dito = false
    @ObservationIgnored private var presa = CGPoint.zero
    @ObservationIgnored private var scelto = false

    // MARK: Il dito

    func prendi() { dito = true; presa = CGPoint(x: x.x, y: y.x); scelto = false }

    func segui(_ t: CGSize, _ s: CGSize) {
        if !scelto { asse = t.height < 0 && abs(t.height) > abs(t.width) * 1.3 ? .su : .lato; scelto = true }
        if asse == .lato {
            x.posa(presa.x + t.width); y.posa(presa.y + t.height * 0.15); quota.posa(max(-1, min(1, x.x / (s.width * 0.42))))
        } else { x.posa(presa.x + t.width * 0.15); y.posa(min(0, presa.y + t.height)); quota.posa(0) }
    }

    /// Conta dove la foto andrebbe a finire, non solo dove è: basta un colpetto deciso. Sotto i 40 punti è un tocco incerto e non decide mai.
    func lascia(_ v: CGSize, _ s: CGSize) -> Scelta? {
        if asse == .su { return y.x < -60 && y.x + v.height * 0.12 < -150 ? .dopo : nil }
        let f = x.x + v.width * 0.12
        guard abs(x.x) > 40, abs(f) > s.width * 0.28, f * x.x > 0 else { return nil }
        return f < 0 ? .elimina : .tieni
    }

    /// Spingendo in su si rimanda: il comando che lo dice si accende.
    var versoDopo: Bool { dito && asse == .su && y.x < -70 }

    func torna(_ v: CGSize = .zero, fermo: Bool) { dito = false; quota.va(0, subito: fermo); x.va(0, spinta: v.width, subito: fermo); y.va(0, spinta: v.height, subito: fermo) }

    // MARK: Le scelte

    /// `id` è la carta che se ne va: quella dopo è già in cima, e finisce di salire al suo posto.
    func avanza(_ id: String, _ scelta: Scelta, _ v: CGSize = .zero, _ s: CGSize, fermo: Bool) {
        let mano = dito; dito = false
        guard !fermo else { riparti(); return }
        let u = Uscita(id, x.x, y.x)
        uscite.append(u)
        // Finito il movimento più lungo non serve più: di lato per le scelte, in su per quelle rimandate.
        (scelta == .dopo ? u.y : u.x).ferma = { [weak self, weak u] in if let u { self?.togli(u) } }
        salita.posa(salita.x + avanti(s) - 1); salita.va(0)
        x.posa(0); y.posa(0)
        // Fuori del tutto anche inclinata. Un colpo veloce la porta via alla sua velocità.
        if scelta == .dopo { u.x.va(u.x.x * 1.5 + 1); u.y.va(-s.height * 1.35, spinta: min(-500, v.height)) }
        else { let d: CGFloat = scelta == .elimina ? -1 : 1; u.x.va(d * s.width * 1.45, spinta: d * max(600, abs(v.width))); u.y.va(u.y.x + v.height * 0.12) }
        // Con i tasti la lastra fa in piccolo quello che farebbe sotto il dito.
        guard scelta != .dopo else { quota.va(0); return }
        if !mano { quota.va(scelta == .elimina ? -0.5 : 0.5) }
        Task { try? await Task.sleep(for: .milliseconds(140)); if !dito { quota.va(0) } }
    }

    /// Annullando la carta rientra da dove era uscita, sopra le altre.
    func indietro(_ id: String, _ scelta: Scelta, _ s: CGSize, fermo: Bool) {
        dito = false; quota.va(0, subito: fermo)
        guard !fermo else { riparti(); return }
        if let u = uscite.first(where: { $0.id == id }) { x.posa(u.x.x); y.posa(u.y.x); togli(u) }
        else if scelta == .dopo { x.posa(0); y.posa(-s.height * 1.2) } else { x.posa((scelta == .elimina ? -1 : 1) * s.width * 1.3); y.posa(0) }
        salita.posa(0); x.va(0); y.va(0)
    }

    private func togli(_ u: Uscita) { uscite.removeAll { $0 === u }; u.x.ferma = {}; u.y.ferma = {}; u.x.posa(u.x.x); u.y.posa(u.y.x) }

    func riparti() { dito = false; uscite.forEach(togli); x.posa(0); y.posa(0); quota.posa(0); salita.posa(0) }

    // MARK: Che cosa si vede

    /// Quanto la carta in cima ha già lasciato il posto a quella sotto.
    private func avanti(_ s: CGSize) -> CGFloat { min(1, hypot(x.x, y.x) / max(1, s.width * 0.75)) }
    /// Quanto è in fondo la carta che sta a `posizione` posti dalla cima: 0 è in cima, 1 e 2 spuntano da dietro.
    func fondo(_ posizione: Int, _ s: CGSize) -> CGFloat { posizione == 0 ? max(0, -salita.x) : max(0, CGFloat(posizione) - salita.x - avanti(s)) }
    /// Dove sta una carta rispetto al suo posto, se si muove.
    func mossa(_ id: String, inCima: Bool) -> CGSize? {
        if inCima { return CGSize(width: x.x, height: y.x) }
        return uscite.first { $0.id == id }.map { CGSize(width: $0.x.x, height: $0.y.x) }
    }
}

/// Una carta del mucchio: 0 è quella in cima, 1 e 2 quelle sotto, i negativi quelle già decise.
struct Posto: Identifiable {
    var id: String, posizione: Int
    /// Quanto è grande quando sta in cima, e il posto che ha in verticale: un gruppo ne lascia un po' ai suoi scatti.
    var misura: CGSize, alta: CGFloat
    /// Il posto in alto per i bordi delle carte sotto.
    static let cima: CGFloat = 14
    /// `forma` è quante volte la carta è larga la sua altezza.
    @MainActor init(_ id: String, _ posizione: Int, forma r: CGFloat, larga: CGFloat, alta: CGFloat) {
        let w = max(1, larga - Misure.margine * 2), h = max(1, alta - Self.cima)
        self.id = id; self.posizione = posizione; self.alta = alta; misura = r > w / h ? CGSize(width: w, height: w / r) : CGSize(width: h * r, height: h)
    }
}

/// Il mucchio di carte. Ogni carta ha la sua misura; quelle sotto prendono quella della carta in cima e ne spunta solo il bordo.
struct Pila<C: View>: View {
    var posti: [Posto]
    var nastro: Nastro
    var spazio: CGSize
    @ViewBuilder var carta: (Posto) -> C

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(posti) { p in
                let f = nastro.fondo(p.posizione, spazio), m = p.posizione <= 0 ? nastro.mossa(p.id, inCima: p.posizione == 0) : .zero, q = riquadro(p, f), k = max(q.width / max(1, p.misura.width), q.height / max(1, p.misura.height))
                let dx = m?.width ?? 0, dy = m?.height ?? 0, alzata = p.posizione > 0 ? 0 : min(1, hypot(dx, dy) / 80)
                carta(p).frame(width: p.misura.width, height: p.misura.height).scaleEffect(k).frame(width: q.width, height: q.height).clipShape(.rect(cornerRadius: Misure.angoloCarta))
                    .shadow(color: .notte.opacity(0.3 * alzata), radius: 20, y: 14)
                    .rotationEffect(.degrees(max(-14, min(14, dx / max(1, spazio.width) * 22))))
                    .offset(x: q.minX + dx, y: q.minY + dy)
                    .opacity(p.posizione < 0 ? (m == nil ? 0 : 1) : max(0, min(1, 3 - f)))
                    .zIndex(Double(-p.posizione)).allowsHitTesting(p.posizione == 0).accessibilityHidden(p.posizione != 0)
            }
        }
    }

    /// Dove sta una carta quando è in cima: al centro, un po' più vicina al titolo che ai comandi.
    private func intera(_ p: Posto) -> CGRect { CGRect(x: (spazio.width - p.misura.width) / 2, y: Posto.cima + max(0, p.alta - Posto.cima - p.misura.height) * 0.4, width: p.misura.width, height: p.misura.height) }

    /// Dove sta a quella profondità: a metà strada fra il posto dietro la carta che le sta sopra e il suo.
    private func riquadro(_ p: Posto, _ f: CGFloat) -> CGRect {
        let k = Int(f.rounded(.down)), t = f - CGFloat(k)
        func dietro(_ j: Int) -> CGRect {
            guard j > 0 else { return intera(p) }
            let sopra = intera(posti.first { $0.posizione == p.posizione - j } ?? p), n = CGFloat(j), w = sopra.width * (1 - 0.05 * n)
            return CGRect(x: sopra.midX - w / 2, y: sopra.minY - 6.5 * n, width: w, height: sopra.height * (1 - 0.05 * n))
        }
        let a = dietro(k), b = dietro(k + 1)
        return CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t, width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
    }
}
