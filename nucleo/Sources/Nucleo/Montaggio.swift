import Foundation

/// Sceglie i momenti di un film e li mette a tempo di musica.
public enum Montaggio {
    /// Le foto migliori ma diverse fra loro: ogni nuova scelta perde punti se somiglia a quelle già prese
    /// o se viene dallo stesso momento.
    public static func scegli(_ voci: [Voce], _ analisi: [String: Analisi], quante: Int) -> [String] {
        struct C { var v: Voce; var a: Analisi?; var voto: Float; var t: Double }
        let candidati: [C] = voci.compactMap { v in
            guard v.tratti.isDisjoint(with: [.screenshot, .registrazioneSchermo]) else { return nil }
            let a = analisi[v.id]
            if a?.servizio == true || a?.difetto != nil { return nil }
            var s: Float = (a?.estetica ?? 0) + 0.15 * (a?.nitidezza ?? 0.5)
            if v.preferita { s += 0.8 }
            if v.tratti.contains(.modificata) { s += 0.25 }
            if v.tratti.contains(.ricevuta) { s -= 0.5 }
            if let a, a.volti > 0 { s += 0.25 * a.qualitaVolti + 0.1 * min(a.occhi, 1) }
            if v.video { s += v.durata >= 2 ? 0.2 : -1 }
            return C(v: v, a: a, voto: s, t: v.data?.timeIntervalSince1970 ?? 0)
        }.sorted { ($0.voto, $0.v.id) > ($1.voto, $1.v.id) }
        var presi: [C] = [], resto = Array(candidati.prefix(400))
        while presi.count < quante, !resto.isEmpty {
            var k = 0, meglio = -Float.infinity
            for (i, c) in resto.enumerated() {
                var malus: Float = 0
                for p in presi {
                    var m: Float = 0
                    if let x = c.a?.impronta, let y = p.a?.impronta { m = max(0, x.somiglianza(y) - 0.4) * 1.6 }
                    let minuti = abs(c.t - p.t) / 60
                    if minuti < 90 { m += Float(0.5 * (1 - minuti / 90)) }
                    malus = max(malus, m)
                }
                if c.voto - malus > meglio { meglio = c.voto - malus; k = i }
            }
            let preso = resto.remove(at: k)
            presi.append(preso)
            // Lo stesso scatto non compare due volte, nemmeno se restano posti liberi.
            resto.removeAll { ripete($0.v, $0.a, $0.t, preso.v, preso.a, preso.t) }
        }
        return presi.sorted { ($0.t, $0.v.id) < ($1.t, $1.v.id) }.map(\.v.id)
    }

    private static func ripete(_ v: Voce, _ a: Analisi?, _ t: Double, _ w: Voce, _ b: Analisi?, _ u: Double) -> Bool {
        guard !v.video, !w.video else { return false }
        let secondi = abs(t - u)
        guard let a, let b, let x = a.impronta, let y = b.impronta else { return secondi <= 20 }
        let distanza = (a.firma ^ b.firma).nonzeroBitCount
        return distanza <= 3 || (distanza <= 27 && x.somiglianza(y) >= Simili.soglia(secondi: secondi, servizio: false, severita: .ampia))
    }

    public struct Taglio: Equatable, Sendable {
        public var inizio: Double, durata: Double
        public var fine: Double { inizio + durata }
    }

    /// Assegna a ogni momento un tratto che comincia e finisce su un battito. I video restano di più.
    public static func tagli(battiti: [Double], video: [Bool], minimo: Double = 1.1, minimoVideo: Double = 2.4, coda: Double = 1.6) -> [Taglio] {
        guard !video.isEmpty else { return [] }
        let b = battiti.sorted()
        var t = 0.0, esito: [Taglio] = []
        for (i, v) in video.enumerated() {
            var serve = v ? minimoVideo : minimo
            if i == video.count - 1 { serve += coda }
            let fine = b.first { $0 >= t + serve } ?? (t + serve)
            esito.append(Taglio(inizio: t, durata: fine - t))
            t = fine
        }
        return esito
    }

    /// Trova i battiti di una musica dall'energia misurata a intervalli regolari (`passo` secondi).
    public static func battiti(energia e: [Float], passo: Double) -> [Double] {
        guard e.count > 32, passo > 0 else { return [] }
        // Gli attacchi sono gli aumenti improvvisi di energia.
        var att = [Float](repeating: 0, count: e.count)
        for i in 1..<e.count { att[i] = max(0, log1p(e[i] * 100) - log1p(e[i - 1] * 100)) }
        let finestra = max(3, Int(0.4 / passo))
        var netti = att
        for i in e.indices {
            let r = max(0, i - finestra)..<min(e.count, i + finestra + 1)
            netti[i] = max(0, att[i] - r.reduce(0) { $0 + att[$1] } / Float(r.count))
        }
        // Il tempo che si ripete meglio fra 60 e 180 battiti al minuto, preferendo i ritmi vicini a 110.
        var miglior = 0, voto = -Float.infinity
        let da = max(2, Int(60.0 / 180 / passo)), a = min(e.count / 3, Int(60.0 / 60 / passo))
        guard da < a else { return [] }
        for lag in da...a {
            var s: Float = 0
            for i in lag..<netti.count { s += netti[i] * netti[i - lag] }
            let bpm = 60 / (Double(lag) * passo)
            let gusto = Float(exp(-0.5 * pow(log2(bpm / 110) / 0.6, 2)))
            let v = s / Float(netti.count - lag) * gusto
            if v > voto { voto = v; miglior = lag }
        }
        guard voto > 0 else { return [] }
        // Programmazione dinamica (Ellis 2007): battiti forti e a distanza regolare.
        var punti = netti, da_ = [Int](repeating: -1, count: netti.count)
        for i in netti.indices {
            let r = max(0, i - 2 * miglior)..<max(0, i - miglior / 2)
            var top: Float = 0, k = -1
            for j in r {
                let x = Float(log(Double(i - j) / Double(miglior)))
                let s = punti[j] - 4 * x * x
                if k < 0 || s > top { top = s; k = j }
            }
            if k >= 0, top > 0 { punti[i] += top; da_[i] = k }
        }
        guard var i = punti.indices.suffix(2 * miglior).max(by: { punti[$0] < punti[$1] }) else { return [] }
        var esito: [Double] = []
        while i >= 0 { esito.append(Double(i) * passo); i = da_[i] }
        return esito.reversed()
    }
}
