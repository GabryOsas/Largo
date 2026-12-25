import QuartzCore
import SwiftUI

/// Una molla vera: un numero che insegue una meta con la sua velocità. Si può afferrare a metà strada e ripartire da lì, che è quello che serve sotto un dito.
@MainActor @Observable final class Molla {
    private(set) var x: CGFloat
    @ObservationIgnored private(set) var meta: CGFloat
    @ObservationIgnored private var v: CGFloat = 0
    @ObservationIgnored private let rigida: CGFloat
    @ObservationIgnored private let freno: CGFloat
    @ObservationIgnored private var battito: CADisplayLink?
    @ObservationIgnored var ferma: () -> Void = {}

    init(_ x: CGFloat, rigida: CGFloat = 300, freno: CGFloat = 31) { self.x = x; meta = x; self.rigida = rigida; self.freno = freno }

    /// Mette il numero dov'è il dito, senza inerzia.
    func posa(_ n: CGFloat) { battito?.invalidate(); battito = nil; meta = n; v = 0; if x != n { x = n } }

    func va(_ n: CGFloat, spinta: CGFloat? = nil, subito: Bool = false) {
        if subito { posa(n); ferma(); return }
        meta = n; if let spinta { v = spinta }
        guard battito == nil else { return }
        let b = CADisplayLink(target: Orologio { [weak self] in guard let self else { return false }; self.passo($0); return true }, selector: #selector(Orologio.scatta(_:)))
        b.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        b.add(to: .main, forMode: .common); battito = b
    }

    private func passo(_ d: CFTimeInterval) {
        let n = max(1, Int((min(0.034, d) / 0.004).rounded(.up))), h = CGFloat(min(0.034, d)) / CGFloat(n)
        var p = x
        for _ in 0..<n { v += (-rigida * (p - meta) - freno * v) * h; p += v * h }
        if abs(p - meta) < 0.05, abs(v) < 2 { posa(meta); ferma() } else { x = p }
    }

    private final class Orologio: NSObject {
        /// Dice se la molla c'è ancora: sparita quella, il battito si ferma.
        let fai: @MainActor (CFTimeInterval) -> Bool
        init(_ f: @escaping @MainActor (CFTimeInterval) -> Bool) { fai = f }
        @objc func scatta(_ l: CADisplayLink) { let d = l.targetTimestamp - l.timestamp; if !MainActor.assumeIsolated({ fai(d) }) { l.invalidate() } }
    }
}
