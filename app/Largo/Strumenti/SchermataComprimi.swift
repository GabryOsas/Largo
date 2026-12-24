import AVFoundation
import Photos
import SwiftUI
import Nucleo

struct SchermataComprimi: View {
    var ids: [String]
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var qualita = Compressore.Qualita.alta
    @State private var prima: UIImage?
    @State private var dopo: UIImage?
    @State private var campioneMancato = false
    @State private var lavoro: Task<Void, Never>?
    @State private var passo: (quale: Int, quota: Double)?
    @State private var esito: Esito?
    @State private var guaio: String?

    private struct Esito { var video: Int, saltati: Int, prima: Int64, dopo: Int64 }

    private var utili: [Voce] { ids.compactMap { libreria.voce($0) }.filter { Compressore.conviene($0, qualita) } }

    var body: some View {
        let u = utili
        NavigationStack {
            VStack(spacing: 0) {
                if let esito { fine(esito) } else {
                    anteprima.frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(alignment: .leading, spacing: 18) {
                        cifre(u)
                        Picker("Risoluzione", selection: $qualita) { ForEach(Compressore.Qualita.allCases) { Text($0.nome).tag($0) } }.pickerStyle(.segmented).disabled(passo != nil)
                        if let passo {
                            VStack(alignment: .leading, spacing: 8) {
                                ProgressView(value: (Double(passo.quale) + passo.quota) / Double(max(1, u.count))).tint(.primary)
                                HStack { Text("Video \(min(passo.quale + 1, u.count)) di \(u.count). Lascia Largo aperto.").foregroundStyle(.secondary); Spacer(); Button("Interrompi") { lavoro?.cancel() } }.font(.subheadline)
                            }.frame(minHeight: 72)
                        } else {
                            VStack(spacing: 8) {
                                PulsanteGrande(u.isEmpty ? "Sono già leggeri" : "Comprimi \(Formati.elementi(foto: 0, video: u.count))") { comprimi(u) }.disabled(u.isEmpty).accessibilityIdentifier("avvia-comprimi")
                                Text("Data, luogo e album restano. Alla fine iOS ti chiede di eliminare gli originali.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                            }
                        }
                    }.padding(.horizontal, Misure.margine).padding(.top, 18).padding(.bottom, 10)
                }
            }
            .navigationTitle("Comprimi").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.tint(.primary).disabled(passo != nil) } }
        }
        .interactiveDismissDisabled(passo != nil)
        .task(id: qualita) { await campione() }
        .onDisappear { lavoro?.cancel() }
        .alert("Compressione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
    }

    @ViewBuilder private var anteprima: some View {
        ZStack {
            Color.black
            if let prima { if let dopo { Confronto(prima: prima, dopo: dopo) } else { 
                Image(uiImage: prima).resizable().scaledToFit()
                if campioneMancato { Targa("Anteprima non disponibile") }
                else { ProgressView().tint(.white).padding(14).glassEffect(.regular, in: .circle).accessibilityLabel("Preparo l'anteprima") }
            } } else if let id = ids.first { Foto(id: id, riempi: false) }
            if prima == nil { ProgressView().tint(.white) }
        }
    }

    private func cifre(_ u: [Voce]) -> some View {
        let a = u.reduce(Int64(0)) { $0 + $1.peso }, b = u.reduce(Int64(0)) { $0 + Compressore.previsto($1, qualita) }
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) { Text("Da").font(.footnote).foregroundStyle(.secondary); Text(Formati.byte(a)).font(.largo(.title2)) }
            Spacer()
            VStack(alignment: .leading, spacing: 0) { Text("A circa").font(.footnote).foregroundStyle(.secondary); Text(Formati.byte(b)).font(.largo(.title2)) }
            Spacer()
            VStack(alignment: .leading, spacing: 0) { Text("Recuperi").font(.footnote).foregroundStyle(.secondary); Text(Formati.byte(max(0, a - b))).font(.largo(.title2)) }
        }.lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()).animation(.quieta, value: qualita).accessibilityElement(children: .combine)
    }

    private func fine(_ e: Esito) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer()
            Text(Formati.byte(e.prima - e.dopo)).font(.largo(56, .black)).lineLimit(1).minimumScaleFactor(0.5)
            Text("in meno, \(Formati.elementi(foto: 0, video: e.video)) da \(Formati.byte(e.prima)) a \(Formati.byte(e.dopo))").font(.title3)
            if e.saltati > 0 { Text(e.saltati == 1 ? "Un video è rimasto com'era: comprimerlo non conveniva." : "\(e.saltati) video sono rimasti com'erano: comprimerli non conveniva.").foregroundStyle(.secondary) }
            Text("Gli originali sono in Eliminati di recente: svuotalo da Foto per avere subito lo spazio.").foregroundStyle(.secondary)
            Spacer()
            PulsanteGrande("Fine") { esci() }
        }.padding(.horizontal, 28).padding(.bottom, 10).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Comprime davvero un secondo del video più pesante, così l'anteprima non è una promessa.
    private func campione() async {
        dopo = nil; campioneMancato = false; libreria.precedenze += 1
        defer { libreria.precedenze -= 1 }
        guard let v = ids.compactMap({ libreria.voce($0) }).max(by: { $0.peso < $1.peso }), let a = libreria.asset[v.id] else { return }
        let u = URL.temporaryDirectory.appendingPathComponent("campione-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: u) }
        do {
            let video = try await Compressore.apri(a)
            let t = max(0, v.durata / 2 - 0.5)
            if prima == nil { prima = try await Compressore.fotogramma(video, t + min(0.4, v.durata / 4)) }
            let q = qualita, tratto = CMTimeRange(start: CMTime(seconds: t, preferredTimescale: 600), duration: CMTime(seconds: min(1, v.durata), preferredTimescale: 600))
            nonisolated(unsafe) let sorgente = video
            let prova = Task { try await Compressore.comprimi(sorgente, in: u, q, tratto: tratto) { _ in } }
            // Un secondo di video richiede un attimo: se il codificatore si pianta si va avanti senza anteprima. Il simulatore non ha il codificatore dell'iPhone.
            #if targetEnvironment(simulator)
            let pazienza = 100
            #else
            let pazienza = 20
            #endif
            let limite = Task { try await Task.sleep(for: .seconds(pazienza)); prova.cancel(); campioneMancato = true }
            defer { limite.cancel() }
            try await withTaskCancellationHandler { try await prova.value } onCancel: { prova.cancel(); limite.cancel() }
            if Task.isCancelled { return }
            dopo = try await Compressore.fotogramma(AVURLAsset(url: u), min(0.4, v.durata / 4))
        } catch {
            // Senza anteprima si può comprimere lo stesso: il video finito viene comunque controllato prima di toccare l'originale.
            if !Task.isCancelled, !(error is CancellationError) { if prima == nil { guaio = error.localizedDescription } else { campioneMancato = true } }
        }
    }

    private func comprimi(_ v: [Voce]) {
        passo = (0, 0)
        UIApplication.shared.isIdleTimerDisabled = true; libreria.precedenze += 1
        let q = qualita
        lavoro = Task {
            let cartella = URL.temporaryDirectory.appendingPathComponent("comprimi-" + UUID().uuidString)
            defer { passo = nil; UIApplication.shared.isIdleTimerDisabled = false; libreria.precedenze -= 1; try? FileManager.default.removeItem(at: cartella) }
            do {
                try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
                var coppie: [(vecchio: PHAsset, nuovo: URL)] = [], a: Int64 = 0, b: Int64 = 0, saltati = 0
                for (i, x) in v.enumerated() {
                    try Task.checkCancellation()
                    guard let p = libreria.asset[x.id] else { continue }
                    if await Disco.aggiorna().libero < x.peso + 200_000_000 { throw Guaio("Serve più spazio libero per lavorare su questo video. Elimina prima qualcosa e riprova.") }
                    passo = (i, 0)
                    let video = try await Compressore.apri(p)
                    let u = cartella.appendingPathComponent("\(i).mov")
                    try await Compressore.comprimi(video, in: u, q) { quota in Task { @MainActor in if passo?.quale == i { passo?.quota = quota } } }
                    let dura = (try? await video.load(.duration).seconds) ?? x.durata
                    if let n = await Compressore.valido(u, durata: dura, prima: x.peso) { coppie.append((p, u)); a += x.peso; b += n } else { saltati += 1; try? FileManager.default.removeItem(at: u) }
                }
                try Task.checkCancellation()
                guard !coppie.isEmpty else { throw Guaio("Questi video sono già compressi bene: non conviene rifarli.") }
                do { try await Archivista.sostituisci(coppie) } catch let e as PHPhotosError where e.code == .userCancelled { return }
                Preferenze.condivise.totali.compressi += a - b
                Vibra.riuscito()
                withAnimation(.quieta) { esito = Esito(video: coppie.count, saltati: saltati, prima: a, dopo: b) }
            } catch is CancellationError {} catch { guaio = error.localizedDescription }
        }
    }
}

/// Due versioni della stessa immagine divise da una linea che si trascina.
struct Confronto: View {
    var prima: UIImage, dopo: UIImage
    var etichette = ("Prima", "Dopo")
    @State private var taglio: CGFloat = 0.5
    @GestureState private var zoom: CGFloat = 1

    var body: some View {
        GeometryReader { g in
            let r = prima.size.width / max(1, prima.size.height)
            let w = min(g.size.width, g.size.height * r), h = w / r
            ZStack {
                Image(uiImage: dopo).resizable().frame(width: w, height: h).scaleEffect(zoom)
                Image(uiImage: prima).resizable().frame(width: w, height: h).scaleEffect(zoom)
                    .mask(alignment: .leading) { Rectangle().frame(width: w * taglio) }
                Rectangle().fill(.white).frame(width: 2, height: h).offset(x: w * (taglio - 0.5)).shadow(color: .black.opacity(0.4), radius: 3)
                Image(systemName: "chevron.left.chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.white).frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: .circle).offset(x: w * (taglio - 0.5))
                    .gesture(DragGesture(coordinateSpace: .named("confronto")).onChanged { v in taglio = min(0.98, max(0.02, (v.location.x - (g.size.width - w) / 2) / w)) })
                    .accessibilityElement().accessibilityLabel("Confronto").accessibilityValue("\(Int(taglio * 100)) per cento").accessibilityAdjustableAction { taglio = min(0.98, max(0.02, taglio + ($0 == .increment ? 0.1 : -0.1))) }
                HStack { Targa(etichette.0).opacity(taglio > 0.2 ? 1 : 0); Spacer(); Targa(etichette.1).opacity(taglio < 0.8 ? 1 : 0) }
                    .padding(12).frame(width: w, height: h, alignment: .bottom)
            }
            .frame(width: g.size.width, height: g.size.height).clipped()
            .contentShape(.rect)
            .gesture(MagnifyGesture().updating($zoom) { v, s, _ in s = max(1, min(6, v.magnification)) })
            .coordinateSpace(.named("confronto"))
        }.accessibilityElement(children: .contain).accessibilityIdentifier("confronto")
    }
}

/// Una parola sopra un'immagine. Il fondo scuro serve: su una foto chiara il testo bianco sparisce anche con l'ombra.
private struct Targa: View {
    var testo: String
    init(_ testo: String) { self.testo = testo }
    var body: some View { Text(testo).font(.footnote.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 3).background(.black.opacity(0.5), in: .rect(cornerRadius: 6)) }
}
