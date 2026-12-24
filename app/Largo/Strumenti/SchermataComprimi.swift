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
        VStack(spacing: 0) {
            if let esito { fine(esito) } else {
                anteprima.frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 14) {
                    cifre(u)
                    Scelte(Compressore.Qualita.allCases.map { ($0, $0.nome) }, $qualita).disabled(passo != nil).accessibilityElement(children: .contain).accessibilityLabel("Risoluzione")
                    if let passo {
                        Avanzamento(quota: (Double(passo.quale) + passo.quota) / Double(max(1, u.count)))
                        HStack { Text("Video \(min(passo.quale + 1, u.count)) di \(u.count). Lascia Largo aperto."); Spacer(); Comando("Interrompi") { lavoro?.cancel() } }.font(.subheadline.weight(.medium))
                    } else {
                        Text("Data, luogo e album restano. Alla fine iOS ti chiede di eliminare \(ids.count == 1 ? "l'originale" : "gli originali").").didascalia().frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding(.horizontal, Misure.margine).padding(.top, 16).padding(.bottom, 14)
            }
        }
        .fondo {
            if esito != nil { Lastra("Fine") { esci() } }
            else if passo == nil { Lastra(u.isEmpty ? (ids.count == 1 ? "È già leggero" : "Sono già leggeri") : "Comprimi \(Formati.elementi(foto: 0, video: u.count))") { comprimi(u) }.disabled(u.isEmpty).accessibilityIdentifier("avvia-comprimi") }
        }
        .pagina("Comprimi", indietro: passo == nil ? "Chiudi" : nil, id: "comprimi-chiudi", torna: { esci() })
        .interactiveDismissDisabled(passo != nil)
        .task(id: qualita) { await libreria.pesaSubito(ids); if !Task.isCancelled { await campione() } }
        .onDisappear { lavoro?.cancel() }
        .alert("Compressione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
    }

    @ViewBuilder private var anteprima: some View {
        ZStack {
            Color.inchiostro.opacity(0.1)
            if let prima { if let dopo { Confronto(prima: prima, dopo: dopo) } else { 
                Image(uiImage: prima).resizable().scaledToFit()
                if campioneMancato { Targa("Anteprima non disponibile") }
                else { Targa("Preparo l'anteprima") }
            } } else if let id = ids.first { Foto(id: id, riempi: false) }
            if prima == nil { Targa("Apro il video") }
        }
    }

    private func cifre(_ u: [Voce]) -> some View {
        let a = u.reduce(Int64(0)) { $0 + $1.peso }, b = u.reduce(Int64(0)) { $0 + Compressore.previsto($1, qualita) }
        // Le due parole sono larghe quanto pesano: scegliendo la risoluzione si vede quanto si stringe.
        let larga = Misure.piena * 0.62, dopo = max(Misure.stretta * 0.42, larga * CGFloat(Double(b) / Double(max(1, a))))
        return VStack(alignment: .leading, spacing: 10) {
            misura(Formati.byte(a), "adesso", larga)
            misura(Formati.byte(b), "circa, \(Formati.byte(max(0, a - b))) in meno", dopo)
        }.animation(.gesto, value: qualita).accessibilityElement(children: .ignore).accessibilityLabel("Da \(Formati.byte(a)) a circa \(Formati.byte(b)). Recuperi \(Formati.byte(max(0, a - b)))")
    }

    private func misura(_ t: String, _ s: String, _ larga: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 12) { Parola(t).fill(Color.inchiostro).frame(width: larga, height: 30); Text(s).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText()); Spacer(minLength: 0) }
    }

    private func fine(_ e: Esito) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Scritta(testo: Formati.byte(e.prima - e.dopo), larga: Misure.piena, alta: 74).padding(.top, 18)
            Text("in meno, \(Formati.elementi(foto: 0, video: e.video)) da \(Formati.byte(e.prima)) a \(Formati.byte(e.dopo))").font(.title3.weight(.semibold)).accessibilityLabel("\(Formati.byte(e.prima - e.dopo)) in meno")
            if e.saltati > 0 { Text(e.saltati == 1 ? "Un video è rimasto com'era: comprimerlo non conveniva." : "\(e.saltati) video sono rimasti com'erano: comprimerli non conveniva.") }
            Text("\(e.video == 1 ? "L'originale è" : "Gli originali sono") in Eliminati di recente: svuotalo da Foto per avere subito lo spazio.")
            Spacer()
        }.font(.body.weight(.medium)).padding(.horizontal, Misure.margine).frame(maxWidth: .infinity, alignment: .leading)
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

    private func comprimi(_ scelti: [Voce]) {
        passo = (0, 0)
        UIApplication.shared.isIdleTimerDisabled = true; libreria.precedenze += 1
        let q = qualita
        lavoro = Task {
            let cartella = URL.temporaryDirectory.appendingPathComponent("comprimi-" + UUID().uuidString)
            defer { passo = nil; UIApplication.shared.isIdleTimerDisabled = false; libreria.precedenze -= 1; try? FileManager.default.removeItem(at: cartella) }
            do {
                await libreria.pesaSubito(scelti.map(\.id))
                let v = scelti.map { libreria.voce($0.id) ?? $0 }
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
                Rectangle().fill(Color.lastra).frame(width: 4, height: h).offset(x: w * (taglio - 0.5))
                Rectangle().fill(Color.lastra).frame(width: 28, height: 56).overlay { HStack(spacing: 5) { ForEach(0..<2, id: \.self) { _ in Rectangle().fill(Color.sullaLastra).frame(width: 3, height: 24) } } }.padding(.horizontal, 8).contentShape(.rect)
                    .offset(x: w * (taglio - 0.5))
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
