import AVFoundation
import Photos
import SwiftUI
import Nucleo

/// Accorcia o divide un video senza ricodificarlo: la qualità resta identica.
struct SchermataTaglia: View {
    var id: String
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    private enum Modo: String, CaseIterable { case accorcia = "Accorcia", dividi = "Dividi" }
    @State private var modo = Modo.accorcia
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
    @State private var fatto: String?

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
                        Text(modo == .accorcia ? "\(preciso(da)) – \(preciso(a))" : preciso(testina)).font(.title3.weight(.semibold)).monospacedDigit()
                        Spacer()
                        Text(modo == .accorcia ? preciso(a - da) : preciso(durata)).foregroundStyle(.secondary).monospacedDigit().frame(minWidth: 44, alignment: .trailing)
                    }
                    Nastro(strisce: strisce, durata: durata, accorcia: modo == .accorcia, da: $da, a: $a, testina: $testina) { t in lettore.pause(); gira = false; vai(t) }.frame(height: 58)
                    Picker("Operazione", selection: $modo) { ForEach(Modo.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                    if modo == .accorcia {
                        HStack(spacing: 10) {
                            PulsanteSecondario("Sostituisci") { salva([(da, a)], sostituisci: true) }.disabled(lavora)
                            PulsanteGrande("Salva copia", lavora: lavora) { salva([(da, a)], sostituisci: false) }
                        }.disabled(video == nil || (da < 0.05 && a > durata - 0.05))
                    } else {
                        PulsanteGrande("Dividi in due video", lavora: lavora) { salva([(0, testina), (testina, durata)], sostituisci: false) }.disabled(video == nil || testina < 0.3 || testina > durata - 0.3)
                    }
                    Text(modo == .accorcia ? "Con Sostituisci l'originale va in Eliminati di recente." : "L'originale resta dov'è.").font(.footnote).foregroundStyle(.secondary)
                }.padding(.horizontal, Misure.margine).padding(.top, 14).padding(.bottom, 8)
            }
            .navigationTitle("Taglia").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.tint(.primary).disabled(lavora) } }
        }
        .task { await prepara() }
        .onDisappear { lettore.pause() }
        .alert("Non riuscito", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        .alert(fatto ?? "", isPresented: Binding(get: { fatto != nil }, set: { if !$0 { fatto = nil } })) { Button("OK") { esci() } }
    }

    private func preciso(_ s: Double) -> String { let t = max(0, s); return "\(Int(t) / 60):" + String(format: "%04.1f", t.truncatingRemainder(dividingBy: 60)).replacingOccurrences(of: ".", with: ",") }

    private func vai(_ t: Double) { lettore.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }

    private func suona() {
        guard video != nil else { return }
        if gira { lettore.pause(); gira = false; return }
        let inizio = modo == .accorcia ? da : 0, fine = modo == .accorcia ? a : durata
        if testina < inizio || testina >= fine - 0.1 { testina = inizio; vai(inizio) }
        lettore.play(); gira = true
    }

    private func prepara() async {
        guard let p = libreria.asset[id] else { return }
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
                if testina >= (modo == .accorcia ? a : durata) - 0.04 { lettore.pause(); gira = false }
            }
        } catch { guaio = error.localizedDescription }
    }

    private func salva(_ tratti: [(Double, Double)], sostituisci: Bool) {
        guard let video, let p = libreria.asset[id] else { return }
        lettore.pause(); gira = false; lavora = true
        Task {
            var file: [URL] = []
            defer { lavora = false; file.forEach { try? FileManager.default.removeItem(at: $0) } }
            do {
                for (x, y) in tratti {
                    // Senza ricodifica dove si può; altrimenti alla massima qualità.
                    let u = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
                    let r = CMTimeRange(start: CMTime(seconds: x, preferredTimescale: 600), end: CMTime(seconds: y, preferredTimescale: 600))
                    var riuscito = false
                    for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetHEVCHighestQuality] where !riuscito {
                        guard let s = AVAssetExportSession(asset: video, presetName: preset) else { continue }
                        s.timeRange = r
                        s.metadata = try? await video.load(.metadata)
                        do { try await s.export(to: u, as: .mov); riuscito = true } catch { try? FileManager.default.removeItem(at: u); if preset == AVAssetExportPresetHEVCHighestQuality { throw error } }
                    }
                    guard riuscito else { throw Guaio("Non riesco a tagliare questo video.") }
                    file.append(u)
                }
                if sostituisci {
                    do { try await Archivista.sostituisci([(p, file[0])]) } catch let e as PHPhotosError where e.code == .userCancelled { return }
                } else { for u in file { _ = try await Archivista.salva(video: u, come: p) } }
                Vibra.riuscito()
                fatto = sostituisci ? "Video sostituito" : tratti.count == 2 ? "Due video salvati in Foto" : "Copia salvata in Foto"
            } catch { guaio = error.localizedDescription }
        }
    }
}

/// I fotogrammi in fila, con le maniglie per accorciare o la linea dove dividere.
private struct Nastro: View {
    var strisce: [UIImage]
    var durata: Double
    var accorcia: Bool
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
                if accorcia {
                    Color(.systemBackground).opacity(0.65).frame(width: x(da) - presa).offset(x: presa)
                    Color(.systemBackground).opacity(0.65).frame(width: max(0, presa + w - x(a))).offset(x: x(a))
                    // Il giallo è quello che iOS usa per il taglio in Foto.
                    RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.yellow, lineWidth: 4).frame(width: x(a) - x(da) + presa * 2, height: h).offset(x: x(da) - presa).allowsHitTesting(false)
                }
                RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 4, height: h + 10).shadow(color: .black.opacity(0.45), radius: 2).offset(x: x(testina) - 2)
                Color.clear.contentShape(.rect).gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("nastro")).onChanged { v in testina = accorcia ? min(a, max(da, t(v.location.x))) : t(v.location.x); mosso(testina) })
                if accorcia {
                    maniglia("chevron.compact.left", h).offset(x: x(da) - presa).gesture(DragGesture(coordinateSpace: .named("nastro")).onChanged { v in da = max(0, min(a - 0.3, t(v.location.x + presa / 2))); testina = da; mosso(da) }).accessibilityLabel("Inizio")
                        .accessibilityAdjustableAction { da = max(0, min(a - 0.3, da + ($0 == .increment ? 0.5 : -0.5))); mosso(da) }
                    maniglia("chevron.compact.right", h).offset(x: x(a)).gesture(DragGesture(coordinateSpace: .named("nastro")).onChanged { v in a = min(durata, max(da + 0.3, t(v.location.x - presa / 2))); testina = a; mosso(a) }).accessibilityLabel("Fine")
                        .accessibilityAdjustableAction { a = max(da + 0.3, min(durata, a + ($0 == .increment ? 0.5 : -0.5))); mosso(a) }
                }
            }.coordinateSpace(.named("nastro"))
        }
    }

    private func maniglia(_ s: String, _ h: CGFloat) -> some View {
        Image(systemName: s).font(.system(size: 20, weight: .bold)).foregroundStyle(.black).frame(width: presa, height: h).background(.yellow, in: .rect(cornerRadius: 9, style: .continuous)).contentShape(.rect.inset(by: -12))
    }
}
