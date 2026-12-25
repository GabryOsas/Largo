import SwiftUI
import Nucleo

/// Le foto scorrono in fila. Quella al centro segue il dito e intanto, dall'altra parte, entra la prossima: va a sinistra se si elimina, a destra se si tiene, in su se si rimanda. Che cosa sta per succedere lo dice la lastra, che si allarga.
@MainActor @Observable final class Nastro {
    enum Asse { case lato, su }
    /// Una foto già decisa, finché non è uscita dallo schermo. Ognuna ha la sua molla: decidendo in fretta escono una dietro l'altra.
    @MainActor final class Uscita { let id: String, x: Molla, y: Molla; init(_ id: String, _ p: CGSize) { self.id = id; x = Nastro.passo(p.width); y = Nastro.passo(p.height) } }
    /// Chi esce e chi entra hanno la stessa molla: la distanza fra le due foto non cambia mai.
    private static func passo(_ n: CGFloat = 0) -> Molla { Molla(n, rigida: 230, freno: 29) }

    /// Quanto l'ha spostata il dito.
    let x = Molla(0, rigida: 280, freno: 30), y = Molla(0, rigida: 280, freno: 30)
    /// Quanto manca alla foto appena arrivata per essere al centro.
    private let arrivoX = Nastro.passo(), arrivoY = Nastro.passo()
    /// Da -1, tutta elimina, a 1, tutta tieni.
    let quota = Molla(0, rigida: 320, freno: 30)
    private(set) var asse = Asse.lato
    private(set) var uscite: [Uscita] = []
    /// La mossa viene dal dito, non da un tasto.
    private(set) var dito = false
    /// Tornando indietro, da che parte se ne va la foto che era al centro.
    private var rientro: CGSize?
    @ObservationIgnored private var presa = CGPoint.zero
    @ObservationIgnored private var scelto = false

    // MARK: Il dito

    func prendi() { dito = true; presa = CGPoint(x: x.x, y: y.x); scelto = false }

    func segui(_ t: CGSize, _ s: CGSize) {
        if !scelto { asse = t.height < 0 && abs(t.height) > abs(t.width) * 1.3 ? .su : .lato; scelto = true }
        if asse == .lato { x.posa(presa.x + t.width); y.posa(0); quota.posa(max(-1, min(1, x.x / (s.width * 0.42)))) }
        else { x.posa(0); y.posa(min(0, presa.y + t.height)); quota.posa(0) }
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

    /// `id` è la foto che se ne va: quella dopo è già al suo posto nella fila, e finisce di entrare.
    func avanza(_ id: String, _ scelta: Scelta, _ v: CGSize = .zero, _ s: CGSize, fermo: Bool) {
        let mano = dito; dito = false
        guard !fermo else { riparti(); return }
        let p = centro, salto = Self.salto(s), u = Uscita(id, p)
        uscite.append(u)
        (scelta == .dopo ? u.y : u.x).ferma = { [weak self, weak u] in if let u { self?.togli(u) } }
        if scelta == .dopo {
            let da = p.height + salto.height, spinta = max(-4_000, min(0, v.height))
            arrivoX.posa(0); arrivoY.posa(y.x < 0 ? da : max(da, salto.height))
            u.y.va(-salto.height, spinta: spinta); arrivoY.va(0, spinta: spinta); quota.va(0)
        } else {
            let d: CGFloat = scelta == .elimina ? -1 : 1, spinta = d * min(4_000, max(0, v.width * d))
            var da = p.width - d * salto.width
            // Con un tasto la prossima non si vedeva ancora: parte sempre da fuori.
            if x.x * d <= 0 { da = d < 0 ? max(da, salto.width) : min(da, -salto.width) }
            arrivoY.posa(0); arrivoX.posa(da)
            u.x.va(d * salto.width, spinta: spinta); arrivoX.va(0, spinta: spinta)
            // Con i tasti la lastra fa in piccolo quello che farebbe sotto il dito.
            if !mano { quota.va(d * 0.5) }
            Task { try? await Task.sleep(for: .milliseconds(170)); if !dito { quota.va(0) } }
        }
        x.posa(0); y.posa(0); rientro = nil
    }

    /// Annullando, la fila scorre all'incontrario: la foto rientra da dove era uscita e quella al centro torna in attesa.
    func indietro(_ id: String, _ scelta: Scelta, _ s: CGSize, fermo: Bool) {
        dito = false; quota.va(0, subito: fermo)
        guard !fermo else { riparti(); return }
        let salto = Self.salto(s)
        let fuori = scelta == .dopo ? CGSize(width: 0, height: -salto.height) : CGSize(width: scelta == .elimina ? -salto.width : salto.width, height: 0)
        let u = uscite.first { $0.id == id }
        x.posa(0); y.posa(0); arrivoX.posa(u?.x.x ?? fuori.width); arrivoY.posa(u?.y.x ?? fuori.height)
        if let u { togli(u) }
        rientro = CGSize(width: -fuori.width, height: -fuori.height)
        (scelta == .dopo ? arrivoY : arrivoX).ferma = { [weak self] in self?.rientro = nil }
        arrivoX.va(0); arrivoY.va(0)
    }

    private func togli(_ u: Uscita) { uscite.removeAll { $0 === u }; u.x.ferma = {}; u.y.ferma = {}; u.x.posa(u.x.x); u.y.posa(u.y.x) }

    func riparti() { dito = false; uscite.forEach(togli); rientro = nil; [x, y, arrivoX, arrivoY, quota].forEach { $0.posa(0) } }

    // MARK: Che cosa si vede

    /// Quanto è lontana la foto accanto: ferma, resta appena fuori dallo schermo.
    private static func salto(_ s: CGSize) -> CGSize { CGSize(width: s.width, height: s.height * 1.35) }
    private var centro: CGSize { CGSize(width: x.x + arrivoX.x, height: y.x + arrivoY.x) }

    /// Dove sta una foto rispetto al centro, se si vede: 0 è quella da decidere, 1 la prossima, i negativi quelle già decise.
    func dove(_ id: String, _ posizione: Int, _ s: CGSize) -> CGSize? {
        if posizione == 0 { return centro }
        if posizione < 0 { return uscite.first { $0.id == id }.map { CGSize(width: $0.x.x, height: $0.y.x) } }
        guard posizione == 1 else { return nil }
        let salto = Self.salto(s), c = centro
        let lato: CGSize? = x.x != 0 ? CGSize(width: x.x < 0 ? salto.width : -salto.width, height: 0) : y.x < 0 ? CGSize(width: 0, height: salto.height) : rientro
        return lato.map { CGSize(width: c.width + $0.width, height: c.height + $0.height) }
    }
}

/// Una foto della fila: 0 è quella al centro, 1 e 2 le prossime, i negativi quelle già decise.
struct Posto: Identifiable {
    var id: String, posizione: Int
    /// Quanto è grande, e il posto che ha in verticale: un gruppo ne lascia un po' ai suoi scatti.
    var misura: CGSize, alta: CGFloat
    /// L'aria sopra.
    static let cima: CGFloat = 6
    /// `forma` è quante volte la foto è larga la sua altezza.
    @MainActor init(_ id: String, _ posizione: Int, forma r: CGFloat, larga: CGFloat, alta: CGFloat) {
        let w = max(1, larga - Misure.margine * 2), h = max(1, alta - Self.cima)
        self.id = id; self.posizione = posizione; self.alta = alta; misura = r > w / h ? CGSize(width: w, height: w / r) : CGSize(width: h * r, height: h)
    }
}

/// La fila di foto. Ognuna ha la sua misura e se ne vede una per volta; quelle vicine sono già pronte appena fuori.
struct Pila<C: View>: View {
    var posti: [Posto]
    var nastro: Nastro
    var spazio: CGSize
    @ViewBuilder var carta: (Posto) -> C

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(posti) { p in
                let m = nastro.dove(p.id, p.posizione, spazio)
                carta(p).frame(width: p.misura.width, height: p.misura.height).clipShape(.rect(cornerRadius: Misure.angoloCarta))
                    // Al centro, un po' più vicina al titolo che ai comandi.
                    .offset(x: (spazio.width - p.misura.width) / 2 + (m?.width ?? 0), y: Posto.cima + max(0, p.alta - Posto.cima - p.misura.height) * 0.4 + (m?.height ?? 0))
                    .opacity(m == nil ? 0 : 1).zIndex(Double(-p.posizione)).allowsHitTesting(p.posizione == 0).accessibilityHidden(p.posizione != 0)
            }
        }
    }
}
