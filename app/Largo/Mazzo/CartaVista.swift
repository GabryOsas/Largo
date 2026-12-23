import AVFoundation
import Photos
import PhotosUI
import SwiftUI
import Nucleo

/// Una carta del mazzo: foto, video, Live Photo oppure un gruppo di scatti simili con la sua striscia.
struct CartaVista: View {
    var carta: Mazzo.Carta
    var attiva: Bool
    @Binding var scelta: String?
    var spinta: CGSize
    var soglia: CGFloat
    @Binding var zooma: Bool
    @Environment(Libreria.self) private var libreria

    private static let striscia: CGFloat = 104

    var body: some View {
        GeometryReader { g in
            switch carta {
            case let .singola(id):
                contenuto(id, g.size, quante: 1)
            case let .gruppo(gr):
                let ora = attiva ? (scelta ?? gr.migliore) : gr.migliore
                VStack(spacing: 0) {
                    contenuto(ora, CGSize(width: g.size.width, height: g.size.height - Self.striscia), quante: gr.voci.count)
                    striscia(gr, ora).frame(height: Self.striscia)
                }
            }
        }
    }

    private func contenuto(_ id: String, _ s: CGSize, quante: Int) -> some View {
        let v = libreria.voce(id)
        let r = CGFloat(max(1, v?.larghezza ?? 3)) / CGFloat(max(1, v?.altezza ?? 4))
        let w = min(s.width, s.height * r), h = min(s.height, s.width / r)
        return Contenuto(id: id, attiva: attiva, zooma: $zooma)
            .frame(width: w, height: h)
            .clipShape(.rect(cornerRadius: Misure.angolo, style: .continuous))
            .overlay { Giudizio(spinta: spinta, soglia: soglia, quante: quante).clipShape(.rect(cornerRadius: Misure.angolo, style: .continuous)) }
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
            .frame(width: s.width, height: s.height)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(descrizione(v))
    }

    private func descrizione(_ v: Voce?) -> String {
        guard let v else { return "Foto" }
        return [v.video ? "Video di \(Formati.durata(v.durata))" : v.tratti.contains(.screenshot) ? "Screenshot" : "Foto", v.data?.giornoCompleto, v.testoPeso, v.preferita ? "preferita" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    private func striscia(_ g: Gruppo, _ ora: String) -> some View {
        VStack(spacing: 8) {
            Text(didascalia(g, ora)).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 10)
            ScrollViewReader { p in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(g.voci, id: \.self) { id in
                            Button { withAnimation(.easeOut(duration: 0.15)) { scelta = id }; Vibra.soglia() } label: {
                                Foto(id: id).frame(width: 46, height: 58).clipShape(.rect(cornerRadius: 9, style: .continuous))
                                    .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white, lineWidth: id == ora ? 2.5 : 0) }
                                    .opacity(id == ora ? 1 : 0.55)
                            }
                            .buttonStyle(.plain).id(id)
                            .accessibilityLabel(id == g.migliore ? "Scatto consigliato" : "Scatto").accessibilityAddTraits(id == ora ? .isSelected : [])
                        }
                    }.frame(minWidth: 0).padding(.horizontal, 4)
                }
                .scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment)
                .onAppear { p.scrollTo(ora) }
            }
        }
    }

    private func didascalia(_ g: Gruppo, _ ora: String) -> String {
        let testa = g.stessaImmagine ? "\(g.voci.count) copie della stessa foto" : "\(g.voci.count) foto simili"
        guard ora == g.migliore, !g.motivi.isEmpty else { return testa }
        return testa + ". Consigliata: " + g.motivi.map(\.rawValue).enumerated().map { $0 == 0 ? $1.minuscola : $1.minuscola }.joined(separator: ", ")
    }
}

extension String {
    var minuscola: String { prefix(1).lowercased() + dropFirst() }
}

/// Mentre trascini, la foto prende il colore della scelta e un segno la conferma.
private struct Giudizio: View {
    var spinta: CGSize
    var soglia: CGFloat
    var quante: Int
    var body: some View {
        let x = spinta.width, su = spinta.height < -30 && abs(spinta.height) > abs(x) * 1.3
        let f = su ? min(1, -spinta.height / 170) : min(1, abs(x) / max(1, soglia))
        let (colore, simbolo, testo): (Color, String, String) = su ? (.black, "bookmark.fill", "Decidi dopo") : x < 0 ? (.red, "trash.fill", quante > 1 ? "Elimina tutte" : "Elimina") : (.green, "checkmark", quante > 1 ? "Tieni tutte" : "Tieni")
        ZStack {
            colore.opacity(Double(f) * (su ? 0.45 : 0.30))
            VStack(spacing: 10) {
                Image(systemName: simbolo).font(.system(size: 34, weight: .bold)).frame(width: 84, height: 84).background(colore == .black ? Color.white.opacity(0.25) : colore, in: .circle)
                Text(testo).font(.largo(.title3))
            }
            .foregroundStyle(.white).shadow(color: .black.opacity(0.3), radius: 10)
            .scaleEffect(0.7 + 0.3 * f).opacity(Double(max(0, f * 1.6 - 0.45)))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Il contenuto vero: immagine zoomabile, filmato con i suoi comandi o Live Photo.
private struct Contenuto: View {
    var id: String
    var attiva: Bool
    /// Mentre si ingrandisce con due dita la carta non deve scivolare via.
    @Binding var zooma: Bool
    @Environment(Libreria.self) private var libreria
    @GestureState private var zoom: (scala: CGFloat, ancora: UnitPoint) = (1, .center)

    var body: some View {
        let v = libreria.voce(id)
        ZStack {
            Foto(id: id, riempi: false)
            if attiva, let a = libreria.asset[id] {
                if v?.video == true { Filmato(asset: a).id(id) } else if v?.tratti.contains(.live) == true { LiveVista(asset: a).id(id) }
            } else if v?.video == true {
                Image(systemName: "play.fill").font(.title).sopraFoto()
            }
        }
        .scaleEffect(zoom.scala, anchor: zoom.ancora)
        .animation(.gesto, value: zoom.scala)
        .simultaneousGesture(MagnifyGesture().updating($zoom) { g, s, _ in s = (max(1, min(5, g.magnification)), g.startAnchor) })
        .onChange(of: zoom.scala != 1) { _, si in if attiva { zooma = si } }
    }
}

// MARK: Video

private struct Filmato: View {
    var asset: PHAsset
    @Environment(Preferenze.self) private var prefs
    /// Nasce solo quando serve: crearne uno a ogni ridisegno costerebbe fluidità.
    @State private var lettore: AVPlayer?
    @State private var gira = true
    @State private var tempo = 0.0
    @State private var durata = 1.0
    @State private var cerca = false
    @State private var carica = true

    var body: some View {
        ZStack(alignment: .bottom) {
            VistaLettore(lettore: lettore)
            HStack(spacing: 12) {
                Button { gira.toggle(); gira ? lettore?.play() : lettore?.pause() } label: { Image(systemName: gira ? "pause.fill" : "play.fill").frame(width: 30, height: 30).contentTransition(.symbolEffect(.replace)) }
                    .accessibilityLabel(gira ? "Pausa" : "Riproduci")
                Slider(value: $tempo, in: 0...max(0.1, durata)) { m in
                    cerca = m
                    if m { lettore?.pause() } else if gira { lettore?.play() }
                }
                .tint(.white).accessibilityLabel("Posizione")
                Text(Formati.durata(max(0, durata - tempo))).font(.caption.weight(.medium)).monospacedDigit().frame(minWidth: 34, alignment: .trailing)
                Button { prefs.videoMuti.toggle(); lettore?.isMuted = prefs.videoMuti; suono() } label: { Image(systemName: prefs.videoMuti ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 30, height: 30) }
                    .accessibilityLabel(prefs.videoMuti ? "Attiva audio" : "Togli audio")
            }
            .foregroundStyle(.white).buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule).padding(10)
            if carica { ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .onChange(of: tempo) { if cerca { lettore?.seek(to: CMTime(seconds: tempo, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: CMTime(value: 1, timescale: 20)) } }
        .task { await prepara() }
        .onDisappear { lettore?.pause(); lettore?.replaceCurrentItem(with: nil) }
    }

    private func prepara() async {
        guard let p = await Self.brano(asset), !Task.isCancelled else { carica = false; return }
        let lettore = AVPlayer(playerItem: p)
        self.lettore = lettore
        lettore.isMuted = prefs.videoMuti
        suono()
        lettore.actionAtItemEnd = .none
        durata = max(0.1, asset.duration); carica = false
        lettore.play()
        await lettore.segui(p, ogni: 0.1) { t in
            // Arrivato in fondo ricomincia.
            guard let t else { await lettore.seek(to: .zero); return }
            if !cerca { tempo = min(durata, max(0, t)) }
        }
    }

    /// Senza audio non si ferma la musica in ascolto; con l'audio si sente anche con il telefono in silenzioso, come in Foto.
    private func suono() { try? AVAudioSession.sharedInstance().setCategory(prefs.videoMuti ? .ambient : .playback) }

    static func brano(_ a: PHAsset) async -> AVPlayerItem? {
        let o = PHVideoRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .automatic
        return await withCheckedContinuation { c in
            PHImageManager.default().requestPlayerItem(forVideo: a, options: o) { p, _ in c.resume(returning: p) }
        }
    }
}

extension AVPlayer {
    /// Racconta a che punto è il video, e nil quando finisce, fino a che la schermata non si chiude.
    /// Chiederlo con `currentTime()` terrebbe ferma l'interfaccia mentre il video si apre: qui è il lettore che avvisa.
    @MainActor func segui(_ brano: AVPlayerItem, ogni: Double, _ fai: @MainActor (Double?) async -> Void) async {
        let (tempi, invia) = AsyncStream.makeStream(of: Double?.self)
        let ora = addPeriodicTimeObserver(forInterval: CMTime(seconds: ogni, preferredTimescale: 600), queue: .main) { t in if t.seconds.isFinite { invia.yield(t.seconds) } }
        let fine = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: brano, queue: .main) { _ in invia.yield(nil) }
        defer { removeTimeObserver(ora); NotificationCenter.default.removeObserver(fine) }
        for await t in tempi { await fai(t) }
    }
}

struct VistaLettore: UIViewRepresentable {
    var lettore: AVPlayer?
    var riempi = false
    final class Tela: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var strato: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> Tela { let t = Tela(); t.strato.player = lettore; t.strato.videoGravity = riempi ? .resizeAspectFill : .resizeAspect; t.isUserInteractionEnabled = false; return t }
    func updateUIView(_ t: Tela, context: Context) { if t.strato.player !== lettore { t.strato.player = lettore } }
}

// MARK: Live Photo

private struct LiveVista: View {
    var asset: PHAsset
    @State private var live: PHLivePhoto?
    @State private var gira = 0

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                if let live { TelaLive(live: live, gira: gira).allowsHitTesting(false) }
                Button { gira += 1 } label: { Label("Live", systemImage: "livephoto").font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 6) }
                    .buttonStyle(.plain).foregroundStyle(.white).glassEffect(.regular.interactive(), in: .capsule).padding(12)
                    .opacity(live == nil ? 0 : 1).accessibilityLabel("Riproduci Live Photo")
            }
            .task { await carica(g.size) }
        }
    }

    private func carica(_ s: CGSize) async {
        let o = PHLivePhotoRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .opportunistic
        let flusso = AsyncStream<PHLivePhoto> { c in
            let id = PHImageManager.default().requestLivePhoto(for: asset, targetSize: CGSize(width: s.width * 3, height: s.height * 3), contentMode: .aspectFit, options: o) { l, info in
                if let l { c.yield(l) }
                if !((info?[PHImageResultIsDegradedKey] as? Bool) ?? false) { c.finish() }
            }
            c.onTermination = { _ in PHImageManager.default().cancelImageRequest(id) }
        }
        for await l in flusso { live = l }
    }
}

private struct TelaLive: UIViewRepresentable {
    var live: PHLivePhoto
    var gira: Int
    func makeUIView(context: Context) -> PHLivePhotoView { let v = PHLivePhotoView(); v.contentMode = .scaleAspectFit; v.isMuted = true; return v }
    func updateUIView(_ v: PHLivePhotoView, context: Context) {
        if v.livePhoto !== live { v.livePhoto = live }
        if context.coordinator.ultimo != gira { context.coordinator.ultimo = gira; v.startPlayback(with: .full) }
    }
    final class Memoria { var ultimo = 0 }
    func makeCoordinator() -> Memoria { Memoria() }
}

// MARK: Condivisione

struct Condiviso: Identifiable {
    let id = UUID()
    var elementi: [Any]
    @MainActor static func prepara(_ id: String, _ l: Libreria) async -> Condiviso? {
        guard let a = l.asset[id] else { return nil }
        let r = await Archivista.risorse(a, .userInitiated)
        guard let p = r.first(where: { $0.type == .fullSizePhoto || $0.type == .fullSizeVideo }) ?? r.first(where: { $0.type == .photo || $0.type == .video }) else { return nil }
        guard let u = try? await Archivista.scarica(p, in: .temporaryDirectory) else { return nil }
        return Condiviso(elementi: [u])
    }
}

struct Condivisione: UIViewControllerRepresentable {
    var elementi: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let c = UIActivityViewController(activityItems: elementi, applicationActivities: nil), file = elementi.compactMap { $0 as? URL }.filter(\.isFileURL)
        c.completionWithItemsHandler = { _, _, _, _ in for u in file { try? FileManager.default.removeItem(at: u) } }
        return c
    }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
