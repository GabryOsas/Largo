import AVFoundation
import Photos
import PhotosUI
import SwiftUI
import Nucleo

/// Una carta del mazzo: sempre grande uguale, con dentro la foto intera, il video, la Live Photo oppure un gruppo di scatti simili con la sua striscia.
struct CartaVista: View {
    var carta: Mazzo.Carta
    var attiva: Bool
    @Binding var scelta: String?
    @Binding var zooma: Bool
    var spazio: CGSize
    @Environment(Libreria.self) private var libreria

    private static let quadro: CGFloat = 55, striscia: CGFloat = quadro + 44

    /// Quanto è alta la carta: nei gruppi lascia sotto il posto alla striscia.
    static func alta(_ c: Mazzo.Carta, _ s: CGSize) -> CGFloat { if case .gruppo = c { max(1, s.height - striscia) } else { s.height } }

    var body: some View {
        VStack(spacing: 0) {
            switch carta {
            case let .singola(id): contenuto(id)
            case let .gruppo(g):
                let ora = attiva ? (scelta ?? g.migliore) : g.migliore
                contenuto(ora); striscia(g, ora)
            }
        }.frame(width: spazio.width, height: spazio.height)
    }

    private func contenuto(_ id: String) -> some View {
        Contenuto(id: id, attiva: attiva, zooma: $zooma).frame(width: max(1, spazio.width - Misure.margine * 2), height: Self.alta(carta, spazio)).background(Color.vassoio).clipShape(.rect(cornerRadius: Misure.angoloCarta))
            .accessibilityElement(children: .contain).accessibilityLabel(descrizione(libreria.voce(id)))
    }

    private func descrizione(_ v: Voce?) -> String {
        guard let v else { return "Foto" }
        return [v.video ? "Video di \(Formati.durata(v.durata))" : v.tratti.contains(.screenshot) ? "Screenshot" : "Foto", v.data?.giornoCompleto, v.testoPeso, v.preferita ? "preferita" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    /// Gli scatti del gruppo in fila, tutti uguali: quello bordato è in vista ed è quello che resta.
    private func striscia(_ g: Gruppo, _ ora: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("\(Text(g.stessaImmagine ? "\(g.voci.count) copie identiche." : "\(g.voci.count) foto simili.").fontWeight(.bold)) \(didascalia(g, ora))")
                .font(.subheadline).foregroundStyle(Color.inchiostro).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, Misure.margine)
            ScrollViewReader { p in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(g.voci, id: \.self) { id in
                            Button { withAnimation(.gesto) { scelta = id }; Vibra.soglia() } label: {
                                Foto(id: id).frame(width: Self.quadro, height: Self.quadro).clipShape(.rect(cornerRadius: Misure.angoloFoto))
                                    .overlay { if id == ora { RoundedRectangle(cornerRadius: Misure.angoloFoto + 1, style: .continuous).stroke(Color.carta, lineWidth: 2).padding(-1); RoundedRectangle(cornerRadius: Misure.angoloFoto + 3, style: .continuous).stroke(Color.inchiostro, lineWidth: 3).padding(-3) } }
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain).id(id)
                            .accessibilityLabel(id == g.migliore ? "Scatto consigliato" : "Scatto").accessibilityAddTraits(id == ora ? .isSelected : [])
                        }
                    }.padding(.vertical, 5)
                }
                .scrollIndicators(.hidden).contentMargins(.horizontal, Misure.margine, for: .scrollContent)
                .onAppear { p.scrollTo(ora) }
            }
        }.padding(.top, 10).frame(width: spazio.width, height: Self.striscia, alignment: .topLeading)
    }

    private func didascalia(_ g: Gruppo, _ ora: String) -> String {
        guard !g.stessaImmagine else { return "Basta tenerne una." }
        guard ora == g.migliore else { return "Resta quella scelta qui sotto." }
        return g.motivi.isEmpty ? "Tocca quella da tenere." : "Consigliata: " + g.motivi.map(\.rawValue.minuscola).joined(separator: ", ") + "."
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
            Foto(id: id, riempi: false, racconta: attiva)
            if attiva, let a = libreria.asset[id] {
                if v?.video == true { Filmato(asset: a).id(id) } else if v?.tratti.contains(.live) == true { LiveVista(asset: a).id(id) }
            } else if v?.video == true { Targa(Formati.durata(v!.durata)) }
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
    @State private var mancato = false
    /// Cresce quando il video va aperto di nuovo.
    @State private var volta = 0
    @Environment(\.scenePhase) private var fase

    var body: some View {
        ZStack(alignment: .bottom) {
            VistaLettore(lettore: lettore)
            HStack(spacing: 14) {
                Button { gira.toggle(); gira ? lettore?.play() : lettore?.pause() } label: { Image(systemName: gira ? "pause.fill" : "play.fill").frame(width: 28, height: 48).contentShape(.rect.inset(by: -8)) }.accessibilityLabel(gira ? "Pausa" : "Riprendi")
                Cursore(valore: tempo, fino: durata, preso: { m in
                    cerca = m
                    if m { lettore?.pause() } else if gira { lettore?.play() }
                }, vai: { t in
                    tempo = t
                    lettore?.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: CMTime(value: 1, timescale: 20))
                })
                Text(Formati.durata(max(0, durata - tempo))).font(.footnote.weight(.semibold)).monospacedDigit().frame(minWidth: 34, alignment: .trailing)
                Button { prefs.videoMuti.toggle(); lettore?.isMuted = prefs.videoMuti; suono() } label: { Image(systemName: prefs.videoMuti ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 32, height: 48).contentShape(.rect.inset(by: -6)) }
                    .accessibilityLabel(prefs.videoMuti ? "Attiva audio" : "Togli audio")
            }
            .font(.body.weight(.semibold)).foregroundStyle(Color.alba).buttonStyle(.plain).padding(.horizontal, 14).background(Color.notte).dynamicTypeSize(...DynamicTypeSize.xLarge)
            if carica { VStack(spacing: 12) { ProgressView().tint(.white).controlSize(.large); if mancato { Targa("iCloud non risponde, riprovo") } }.frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .task(id: volta) { await prepara() }
        // Uscendo iOS ferma il video, e dopo un po' lo chiude: al ritorno riparte da solo.
        .onChange(of: fase) { _, f in
            guard f == .active, !carica else { return }
            if lettore?.currentItem == nil || lettore?.currentItem?.status == .failed { volta += 1 } else if gira { lettore?.play() }
        }
        .onDisappear { lettore?.pause(); lettore?.replaceCurrentItem(with: nil) }
    }

    private func prepara() async {
        carica = true
        var trovato = await Self.brano(asset), pausa = 1.0
        while trovato == nil, !Task.isCancelled {
            mancato = true
            try? await Task.sleep(for: .seconds(pausa)); pausa = min(20, pausa * 2)
            trovato = await Self.brano(asset)
        }
        guard let p = trovato, !Task.isCancelled else { return }
        mancato = false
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

/// Il movimento si apre solo toccando il comando, e si vede solo mentre va: sopra la foto già nitida non si appoggia mai una sua copia sfocata.
private struct LiveVista: View {
    var asset: PHAsset
    @State private var live: PHLivePhoto?
    @State private var gira = false
    @State private var apre = false

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                if let live, gira { TelaLive(live: live) { gira = false }.allowsHitTesting(false) }
                Button { Task { await suona(g.size) } } label: { Targa(apre ? "Apro la Live" : "Riproduci Live").padding(14).contentShape(.rect) }
                    .buttonStyle(.plain).disabled(apre || gira).opacity(gira ? 0 : 1).accessibilityLabel("Riproduci Live Photo")
            }
        }
    }

    private func suona(_ s: CGSize) async {
        if live == nil {
            apre = true; defer { apre = false }
            let o = PHLivePhotoRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .highQualityFormat
            live = await withCheckedContinuation { c in
                PHImageManager.default().requestLivePhoto(for: asset, targetSize: CGSize(width: s.width * 3, height: s.height * 3), contentMode: .aspectFit, options: o) { l, _ in c.resume(returning: l) }
            }
        }
        gira = live != nil
    }
}

private struct TelaLive: UIViewRepresentable {
    var live: PHLivePhoto
    var finita: () -> Void
    func makeUIView(context: Context) -> PHLivePhotoView {
        let v = PHLivePhotoView(); v.contentMode = .scaleAspectFit; v.isMuted = true; v.livePhoto = live; v.delegate = context.coordinator; v.startPlayback(with: .full); return v
    }
    func updateUIView(_ v: PHLivePhotoView, context: Context) {}
    final class Fine: NSObject, PHLivePhotoViewDelegate {
        let finita: () -> Void
        init(_ f: @escaping () -> Void) { finita = f }
        func livePhotoView(_ v: PHLivePhotoView, didEndPlaybackWith s: PHLivePhotoViewPlaybackStyle) { finita() }
    }
    func makeCoordinator() -> Fine { Fine(finita) }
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
