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
        NavigationStack {
            VStack(spacing: 0) {
                ZStack {
                    Color.black
                    // La copertina subito: aprire un video lungo richiede qualche istante.
                    Foto(id: id, riempi: false)
                    VistaLettore(lettore: lettore)
                    if video == nil { ProgressView().tint(.white) }
                }.contentShape(.rect).onTapGesture { suona() }
                VStack(spacing: 18) {
                    HStack {
                        Button { suona() } label: { Image(systemName: gira ? "pause.fill" : "play.fill").font(.title3).frame(width: 44, height: 44).contentTransition(.symbolEffect(.replace)) }.buttonStyle(.plain).accessibilityLabel(gira ? "Pausa" : "Riproduci")
                        Spacer()
                        Text("\(preciso(da)) – \(preciso(a))").font(.title3.weight(.semibold)).monospacedDigit()
                        Spacer()
                        Text(preciso(a - da)).foregroundStyle(.secondary).monospacedDigit().frame(minWidth: 44, alignment: .trailing)
                    }
                    Nastro(strisce: strisce, durata: durata, da: $da, a: $a, testina: $testina) { t in lettore.pause(); gira = false; vai(t) }.frame(height: 58)
                    PulsanteGrande(accorciato ? "Taglia e recupera circa \(Formati.byte(risparmio))" : "Taglia", lavora: lavora) { salva() }.disabled(video == nil || !accorciato).accessibilityIdentifier("taglia-salva")
                    Text(accorciato ? "L'originale va in Eliminati di recente." : "Trascina i bordi gialli per togliere l'inizio o la fine.").font(.footnote).foregroundStyle(.secondary)
                }.padding(.horizontal, Misure.margine).padding(.top, 14).padding(.bottom, 8)
            }
            .navigationTitle("Taglia").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.tint(.primary).disabled(lavora) } }
        }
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
        peso = libreria.voce(id)?.peso ?? 0
        do {
            let v = try await Compressore.apri(p)
            durata = max(0.1, try await v.load(.duration).seconds); a = durata; video = v
            lettore.replaceCurrentItem(with: AVPlayerItem(asset: v))
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            Task { for i in 0..<9 { if let f = try? await Compressore.fotogramma(v, durata * (Double(i) + 0.5) / 9, lato: 160) { strisce.append(f) } } }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard gira else { continue }
                testina = min(durata, lettore.currentTime().seconds)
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
private struct Nastro: View {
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
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { i in
                        Group { if i < strisce.count { Image(uiImage: strisce[i]).resizable().scaledToFill() } else { Color(.secondarySystemFill) } }.frame(width: w / 9, height: h).clipped()
                    }
                }.offset(x: presa)
                Color(.systemBackground).opacity(0.65).frame(width: x(da) - presa).offset(x: presa)
                Color(.systemBackground).opacity(0.65).frame(width: max(0, presa + w - x(a))).offset(x: x(a))
                // Il giallo è quello che iOS usa per il taglio in Foto.
                RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.yellow, lineWidth: 4).frame(width: x(a) - x(da) + presa * 2, height: h).offset(x: x(da) - presa).allowsHitTesting(false)
                RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 4, height: h + 10).shadow(color: .black.opacity(0.45), radius: 2).offset(x: x(testina) - 2)
                Color.clear.contentShape(.rect).gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("nastro")).onChanged { v in testina = min(a, max(da, t(v.location.x))); mosso(testina) })
                maniglia("chevron.compact.left", h).offset(x: x(da) - presa).gesture(DragGesture(coordinateSpace: .named("nastro")).onChanged { v in da = max(0, min(a - 0.3, t(v.location.x + presa / 2))); testina = da; mosso(da) }).accessibilityElement().accessibilityLabel("Inizio").accessibilityIdentifier("taglia-inizio")
                    .accessibilityAdjustableAction { da = max(0, min(a - 0.3, da + ($0 == .increment ? 0.5 : -0.5))); mosso(da) }
                maniglia("chevron.compact.right", h).offset(x: x(a)).gesture(DragGesture(coordinateSpace: .named("nastro")).onChanged { v in a = min(durata, max(da + 0.3, t(v.location.x - presa / 2))); testina = a; mosso(a) }).accessibilityElement().accessibilityLabel("Fine").accessibilityIdentifier("taglia-fine")
                    .accessibilityAdjustableAction { a = max(da + 0.3, min(durata, a + ($0 == .increment ? 0.5 : -0.5))); mosso(a) }
            }.coordinateSpace(.named("nastro"))
        }
    }

    private func maniglia(_ s: String, _ h: CGFloat) -> some View {
        Image(systemName: s).font(.system(size: 20, weight: .bold)).foregroundStyle(.black).frame(width: presa, height: h).background(.yellow, in: .rect(cornerRadius: 9, style: .continuous)).contentShape(.rect.inset(by: -12))
    }
}
