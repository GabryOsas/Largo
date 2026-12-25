import AVFoundation
import Photos
import SwiftUI
import Nucleo

/// Toglie l'inizio e la fine di un video senza ricodificarlo: la qualità resta identica e il pezzo inutile non occupa più spazio.
struct SchermataTaglia: View {
    var id: String
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var video: AVAsset?
    @State private var lettore = AVPlayer()
    @State private var durata = 1.0
    @State private var da = 0.0
    @State private var a = 1.0
    @State private var testina = 0.0
    @State private var gira = false
    @State private var strisce: [UIImage] = []
    @State private var lavora = false
    @State private var guaio: String?
    @State private var recuperati: Int64?
    /// Quanto pesa l'originale: si legge una volta sola, perché a taglio fatto non esiste più.
    @State private var peso: Int64 = 0

    private var accorciato: Bool { da >= 0.05 || a <= durata - 0.05 }
    /// Senza ricodifica il peso scende in proporzione alla durata.
    private var risparmio: Int64 { Int64(Double(peso) * max(0, 1 - (a - da) / durata)) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.vassoio
                // La copertina subito: aprire un video lungo richiede qualche istante.
                Foto(id: id, riempi: false)
                VistaLettore(lettore: lettore)
                if video == nil { Targa("Apro il video") }
            }.clipShape(.rect(cornerRadius: Misure.angoloCarta)).contentShape(.rect).onTapGesture { suona() }.padding(.horizontal, Misure.margine).padding(.top, 8)
            VStack(spacing: 10) {
                HStack {
                    Tasto("", simbolo: gira ? "pause.fill" : "play.fill", piccolo: true) { suona() }.accessibilityLabel(gira ? "Pausa" : "Riproduci").frame(width: 90, alignment: .leading)
                    Spacer()
                    Text("\(preciso(da)) – \(preciso(a))").font(.body.weight(.bold)).monospacedDigit()
                    Spacer()
                    Text(preciso(a - da)).font(.subheadline.weight(.medium)).monospacedDigit().frame(width: 90, alignment: .trailing)
                }
                Nastrino(strisce: strisce, durata: durata, da: $da, a: $a, testina: $testina) { t in lettore.pause(); gira = false; vai(t) }.frame(height: 58)
                Text(accorciato ? "Alla fine iOS chiede di eliminare l'originale." : "Trascina i due bordi per togliere l'inizio o la fine.").didascalia().frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.horizontal, Misure.margine).padding(.top, 10).padding(.bottom, 14)
        }
        .fondo { Lastra("Taglia", sotto: accorciato ? "recuperi circa \(Formati.byte(risparmio))" : "prima accorcia il video qui sopra", lavora: lavora) { salva() }.disabled(video == nil || !accorciato).accessibilityLabel(accorciato ? "Taglia e recupera circa \(Formati.byte(risparmio))" : "Taglia").accessibilityIdentifier("taglia-salva") }
        .pagina("Taglia", indietro: lavora ? nil : "Chiudi", id: "taglia-chiudi", torna: { esci() })
        .task { await prepara() }
        .onDisappear { lettore.pause() }
        .alert("Non riuscito", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        .alert("Video accorciato", isPresented: Binding(get: { recuperati != nil }, set: { if !$0 { recuperati = nil } })) { Button("OK") { esci() } } message: { Text("\(Formati.byte(recuperati ?? 0)) in meno, appena svuoti Eliminati di recente.") }
    }

    private func preciso(_ s: Double) -> String { let t = max(0, s); return "\(Int(t) / 60):" + String(format: "%04.1f", t.truncatingRemainder(dividingBy: 60)).replacingOccurrences(of: ".", with: ",") }

    private func vai(_ t: Double) { lettore.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }

    private func suona() {
        guard video != nil else { return }
        if gira { lettore.pause(); gira = false; return }
        if testina < da || testina >= a - 0.1 { testina = da; vai(da) }
        lettore.play(); gira = true
    }

    private func prepara() async {
        guard let p = libreria.asset[id] else { return }
        await libreria.pesaSubito([id]); peso = libreria.voce(id)?.peso ?? 0
        do {
            let v = try await Compressore.apri(p)
            durata = max(0.1, try await v.load(.duration).seconds); a = durata; video = v
            let brano = AVPlayerItem(asset: v)
            lettore.replaceCurrentItem(with: brano)
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            Task { for i in 0..<9 { if let f = try? await Compressore.fotogramma(v, durata * (Double(i) + 0.5) / 9, lato: 160) { strisce.append(f) } } }
            await lettore.segui(brano, ogni: 1.0 / 30) { t in
                guard gira else { return }
                testina = min(a, t ?? a)
                if testina >= a - 0.04 { lettore.pause(); gira = false }
            }
        } catch { guaio = error.localizedDescription }
    }

    private func salva() {
        guard let video, let p = libreria.asset[id] else { return }
        lettore.pause(); gira = false; lavora = true; libreria.precedenze += 1
        let r = CMTimeRange(start: CMTime(seconds: da, preferredTimescale: 600), end: CMTime(seconds: a, preferredTimescale: 600)), prima = peso, attesa = a - da
        Task {
            let u = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
            defer { lavora = false; libreria.precedenze -= 1; try? FileManager.default.removeItem(at: u) }
            do {
                if await Disco.aggiorna().libero < prima + 200_000_000 { throw Guaio("Serve più spazio libero per lavorare su questo video. Elimina prima qualcosa e riprova.") }
                // Senza ricodifica dove si può; altrimenti alla massima qualità.
                var riuscito = false
                for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetHEVCHighestQuality] where !riuscito {
                    guard let s = AVAssetExportSession(asset: video, presetName: preset) else { continue }
                    s.timeRange = r
                    s.metadata = try? await video.load(.metadata)
                    do { try await s.export(to: u, as: .mov); riuscito = true } catch { try? FileManager.default.removeItem(at: u); if preset == AVAssetExportPresetHEVCHighestQuality { throw error } }
                }
                guard riuscito else { throw Guaio("Non riesco a tagliare questo video.") }
                // L'originale si tocca solo se il pezzo nuovo è intero e pesa davvero meno.
                let lungo = try await AVURLAsset(url: u).load(.duration).seconds, nuovo = Int64(try u.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
                guard abs(lungo - attesa) < 1, nuovo > 0 else { throw Guaio("Il taglio non è venuto bene. Il video è rimasto com'era.") }
                guard nuovo < prima else { throw Guaio("Tagliato così non occuperebbe meno spazio. Il video è rimasto com'era.") }
                do { try await Archivista.sostituisci([(p, u)]) } catch let e as PHPhotosError where e.code == .userCancelled { return }
                Preferenze.condivise.totali.compressi += prima - nuovo
                Vibra.riuscito()
                recuperati = prima - nuovo
            } catch { guaio = error.localizedDescription }
        }
    }
}

/// I fotogrammi in fila, con le maniglie per accorciare.
private struct Nastrino: View {
    var strisce: [UIImage]
    var durata: Double
    @Binding var da: Double
    @Binding var a: Double
    @Binding var testina: Double
    var mosso: (Double) -> Void
    private let presa: CGFloat = 20

    var body: some View {
        GeometryReader { g in
            let w = max(1, g.size.width - presa * 2), h = g.size.height
            let x = { (t: Double) in presa + w * CGFloat(t / durata) }
            let t = { (p: CGFloat) in min(durata, max(0, Double((p - presa) / w) * durata)) }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: Misure.angoloFoto, style: .continuous).fill(Color.vassoio)
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { i in
                        Group { if i < strisce.count { Image(uiImage: strisce[i]).resizable().scaledToFill() } else { Color.inchiostro.opacity(0.12) } }.frame(width: w / 9, height: h).clipped()
                    }
                }.offset(x: presa)
                Group {
                Color.carta.opacity(0.72).frame(width: x(da) - presa).offset(x: presa)
                Color.carta.opacity(0.72).frame(width: max(0, presa + w - x(a))).offset(x: x(a))
                }.allowsHitTesting(false)
                RoundedRectangle(cornerRadius: Misure.angoloFoto, style: .continuous).strokeBorder(Color.lastra, lineWidth: 4).frame(width: x(a) - x(da) + presa * 2, height: h).offset(x: x(da) - presa).allowsHitTesting(false)
                // Dove sei nel video: chiara con il bordo scuro, si vede su qualunque fotogramma.
                RoundedRectangle(cornerRadius: 2.5).fill(.white).frame(width: 5, height: h - 8).overlay { RoundedRectangle(cornerRadius: 2.5).strokeBorder(Color.notte, lineWidth: 1) }.offset(x: min(x(a) - 5, max(x(da), x(testina) - 2.5))).allowsHitTesting(false)
                Color.clear.contentShape(.rect).gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("nastro")).onChanged { v in testina = min(a, max(da, t(v.location.x))); mosso(testina) })
                maniglia(h, sinistra: true).offset(x: x(da) - presa).gesture(DragGesture(coordinateSpace: .named("nastro")).onChanged { v in da = max(0, min(a - 0.3, t(v.location.x + presa / 2))); testina = da; mosso(da) }).accessibilityElement().accessibilityLabel("Inizio").accessibilityIdentifier("taglia-inizio")
                    .accessibilityAdjustableAction { da = max(0, min(a - 0.3, da + ($0 == .increment ? 0.5 : -0.5))); mosso(da) }
                maniglia(h, sinistra: false).offset(x: x(a)).gesture(DragGesture(coordinateSpace: .named("nastro")).onChanged { v in a = min(durata, max(da + 0.3, t(v.location.x - presa / 2))); testina = a; mosso(a) }).accessibilityElement().accessibilityLabel("Fine").accessibilityIdentifier("taglia-fine")
                    .accessibilityAdjustableAction { a = max(da + 0.3, min(durata, a + ($0 == .increment ? 0.5 : -0.5))); mosso(a) }
            }.coordinateSpace(.named("nastro"))
        }
    }

    private func maniglia(_ h: CGFloat, sinistra: Bool) -> some View {
        let r = Misure.angoloFoto
        return UnevenRoundedRectangle(topLeadingRadius: sinistra ? r : 0, bottomLeadingRadius: sinistra ? r : 0, bottomTrailingRadius: sinistra ? 0 : r, topTrailingRadius: sinistra ? 0 : r, style: .continuous).fill(Color.lastra).frame(width: presa, height: h).overlay { Rectangle().fill(Color.sullaLastra).frame(width: 3, height: 22) }.contentShape(.rect.inset(by: -12))
    }
}
