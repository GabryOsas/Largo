import CoreImage
import ImageIO
import Photos
import SwiftUI
import UniformTypeIdentifiers
import Vision
import Nucleo

/// Migliora e Colora: il risultato accanto all'originale, poi decidi tu se tenerlo.
struct SchermataRitocco: View {
    enum Tipo { case migliora, colora }
    var tipo: Tipo
    var id: String
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var prima: UIImage?
    @State private var dopo: UIImage?
    @State private var quota = 0.0
    @State private var salva = false
    @State private var guaio: String?
    @State private var fatto: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let prima, let dopo { Confronto(prima: prima, dopo: dopo) }
                else {
                    if let prima { Image(uiImage: prima).resizable().scaledToFit().opacity(0.5) }
                    VStack(spacing: 14) {
                        if tipo == .migliora, quota > 0 { ProgressView(value: quota).tint(.white).frame(width: 180) } else { ProgressView().tint(.white) }
                        Text(tipo == .migliora ? "Ricostruisco il dettaglio" : "Aggiungo il colore").font(.subheadline)
                    }.foregroundStyle(.white)
                }
            }
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: 8) {
                    PulsanteGrande("Salva una copia", lavora: salva) { applica(copia: true) }.accessibilityIdentifier("salva-copia")
                    Button("Modifica l'originale") { applica(copia: false) }.font(.headline).frame(maxWidth: .infinity, minHeight: 40)
                    Text("Se modifichi l'originale, in Foto puoi sempre toccare Ripristina.").font(.footnote).foregroundStyle(.secondary)
                }.disabled(dopo == nil || salva).padding(.horizontal, Misure.margine).padding(.vertical, 10)
            }
            .navigationTitle(tipo == .migliora ? "Migliora" : "Colora").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() } } }
        }
        .environment(\.colorScheme, .dark).tint(.white)
        .task { await lavora() }
        .alert("Non riuscito", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") { if dopo == nil { esci() } } } message: { Text(guaio ?? "") }
        .alert(fatto ?? "", isPresented: Binding(get: { fatto != nil }, set: { if !$0 { fatto = nil } })) { Button("OK") { esci() } }
    }

    private func lavora() async {
        guard let a = libreria.asset[id] else { return }
        do {
            let i = try await Immagini.intera(a)
            prima = i
            let t = tipo
            let r = try await Task.detached(priority: .userInitiated) { try await t == .migliora ? Modelli.migliora(i) { q in Task { @MainActor in quota = q } } : Modelli.colora(i) }.valoreAnnullabile
            guard !Task.isCancelled else { return }
            dopo = r; Vibra.riuscito()
        } catch { if !(error is CancellationError) { guaio = error.localizedDescription } }
    }

    private func applica(copia: Bool) {
        guard let dopo, let a = libreria.asset[id] else { return }
        salva = true
        Task {
            defer { salva = false }
            do {
                if copia { try await Ritocco.salvaCopia(dopo, di: a) } else { try await Ritocco.modifica(a, dopo, chi: tipo == .migliora ? "migliora" : "colora") }
                Vibra.riuscito(); fatto = copia ? "Copia salvata in Foto" : "Originale modificato"
            } catch let e as PHPhotosError where e.code == .userCancelled {} catch { guaio = error.localizedDescription }
        }
    }
}

/// Salvataggi delle immagini create dagli strumenti.
enum Ritocco {
    static func file(_ i: UIImage, trasparente: Bool = false) throws -> URL {
        guard let c = i.cgImage else { throw Guaio("Immagine non valida.") }
        let tipo = trasparente ? UTType.png : .heic
        let u = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + (trasparente ? ".png" : ".heic"))
        guard let d = CGImageDestinationCreateWithURL(u as CFURL, tipo.identifier as CFString, 1, nil) else { throw Guaio("Non riesco a creare il file.") }
        CGImageDestinationAddImage(d, c, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(d) else { throw Guaio("Non riesco a scrivere il file.") }
        return u
    }

    static func salvaCopia(_ i: UIImage, trasparente: Bool = false, di a: PHAsset) async throws {
        let u = try file(i, trasparente: trasparente)
        defer { try? FileManager.default.removeItem(at: u) }
        _ = try await Archivista.salva(foto: u, come: a)
    }

    /// Modifica reversibile: Foto conserva l'originale.
    static func modifica(_ a: PHAsset, _ i: UIImage, chi: String) async throws {
        let o = PHContentEditingInputRequestOptions(); o.isNetworkAccessAllowed = true; o.canHandleAdjustmentData = { _ in false }
        let ingresso: PHContentEditingInput? = await withCheckedContinuation { c in a.requestContentEditingInput(with: o) { x, _ in nonisolated(unsafe) let y = x; c.resume(returning: y) } }
        guard let ingresso else { throw Guaio("Non riesco ad aprire l'originale.") }
        let uscita = PHContentEditingOutput(contentEditingInput: ingresso)
        uscita.adjustmentData = PHAdjustmentData(formatIdentifier: "com.gabryosas.largo", formatVersion: "1", data: Data(chi.utf8))
        guard let j = i.jpegData(compressionQuality: 0.92) else { throw Guaio("Immagine non valida.") }
        try j.write(to: uscita.renderedContentURL, options: .atomic)
        nonisolated(unsafe) let u = uscita
        try await PHPhotoLibrary.shared().performChanges { @Sendable in PHAssetChangeRequest(for: a).contentEditingOutput = u }
    }
}

/// Toglie lo sfondo: tocca il soggetto che vuoi, scegli che cosa mettere dietro.
struct SchermataSfondo: View {
    var id: String
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    private enum Dietro: String, CaseIterable { case niente = "Trasparente", bianco = "Bianco", nero = "Nero", sfocato = "Sfocato" }
    @State private var dietro = Dietro.niente
    @State private var intera: UIImage?
    @State private var ritaglio: UIImage?
    @State private var maschera: InstanceMaskObservation?
    @State private var copia: URL?
    @State private var scelti = IndexSet()
    @State private var ritaglia = false
    @State private var salva = false
    @State private var guaio: String?
    @State private var fatto: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { g in
                    ZStack {
                        if let ritaglio, let intera {
                            let r = ritaglio.size.width / max(1, ritaglio.size.height), w = min(g.size.width, g.size.height * r), h = w / r
                            ZStack {
                                switch dietro {
                                case .niente: Scacchi()
                                case .bianco: Color.white
                                case .nero: Color.black
                                case .sfocato: Image(uiImage: intera).resizable().blur(radius: 18, opaque: true)
                                }
                                Image(uiImage: ritaglio).resizable().accessibilityLabel("Soggetto ritagliato").accessibilityIdentifier("ritaglio")
                            }.frame(width: w, height: h).clipped()
                                .contentShape(.rect)
                                .onTapGesture { p in tocca(CGPoint(x: p.x / w, y: 1 - p.y / h)) }
                        } else if let intera { Image(uiImage: intera).resizable().scaledToFit().opacity(0.4); ProgressView() } else { ProgressView() }
                    }.frame(width: g.size.width, height: g.size.height)
                }
                VStack(spacing: 16) {
                    if (maschera?.allInstances.count ?? 0) > 1 { Text("Tocca un soggetto per toglierlo o rimetterlo.").font(.footnote).foregroundStyle(.secondary) }
                    Picker("Sfondo", selection: $dietro) { ForEach(Dietro.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                    HStack(spacing: 10) {
                        PulsanteGrande("Salva in Foto", lavora: salva) { registra() }
                        if let copia { ShareLink(item: copia) { Image(systemName: "square.and.arrow.up").font(.headline).frame(width: 34, height: 34) }.buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large) }
                    }.disabled(ritaglio == nil || ritaglia)
                }.padding(.horizontal, Misure.margine).padding(.vertical, 14)
            }
            .navigationTitle("Togli lo sfondo").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() } } }
        }
        .task { await cerca() }
        .alert("Non riuscito", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") { if ritaglio == nil { esci() } } } message: { Text(guaio ?? "") }
        .alert(fatto ?? "", isPresented: Binding(get: { fatto != nil }, set: { if !$0 { fatto = nil } })) { Button("OK") { esci() } }
    }

    private func cerca() async {
        guard let a = libreria.asset[id] else { return }
        do {
            let i = try await Immagini.intera(a)
            guard let c = Archivista.diritta(i) else { throw Guaio("Non riesco a leggere questa foto.") }
            intera = UIImage(cgImage: c)
            let trovata: InstanceMaskObservation?
            do { trovata = try await Occhio.soggetti(c) } catch is CancellationError { throw CancellationError() } catch { throw Guaio("Il ritaglio non è riuscito su questa foto. Riprova o scegline un'altra.") }
            guard let m = trovata else { throw Guaio("In questa foto non trovo un soggetto da ritagliare.") }
            maschera = m; scelti = m.allInstances
            try await rifai()
        } catch { if !(error is CancellationError), !Task.isCancelled { guaio = error.localizedDescription } }
    }

    private func tocca(_ p: CGPoint) {
        guard let maschera, maschera.allInstances.count > 1 else { return }
        let i = maschera.instanceAtPoint(NormalizedPoint(x: p.x, y: p.y)).intersection(maschera.allInstances)
        guard !i.isEmpty else { return }
        let nuovi = scelti.isSuperset(of: i) ? scelti.subtracting(i) : scelti.union(i)
        guard !nuovi.isEmpty else { return }
        Vibra.tieni(); scelti = nuovi
        Task { do { try await rifai() } catch { guaio = error.localizedDescription } }
    }

    /// Fuori dal filo principale: su una foto da 48 megapixel il ritaglio bloccherebbe lo schermo.
    private func rifai() async throws {
        guard let maschera, let c = intera?.cgImage else { return }
        let chi = scelti
        ritaglia = true; defer { if chi == scelti { ritaglia = false } }
        let r = try await Task.detached(priority: .userInitiated) { try Occhio.ritaglia(maschera, chi, da: c) }.value
        guard chi == scelti else { return }
        guard let r else { throw Guaio("Memoria insufficiente.") }
        let nuovo = UIImage(cgImage: r)
        ritaglio = nuovo
        if let copia { try? FileManager.default.removeItem(at: copia) }
        copia = nil
        Task { copia = try? await Task.detached { try Ritocco.file(nuovo, trasparente: true) }.value }
    }

    private func registra() {
        guard let ritaglio, let intera, let a = libreria.asset[id] else { return }
        salva = true
        let d = dietro
        Task {
            defer { salva = false }
            do {
                if d == .niente { try await Ritocco.salvaCopia(ritaglio, trasparente: true, di: a) } else {
                    let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
                    let s = ritaglio.size
                    let sfondo = d == .sfocato ? CIImage(cgImage: intera.cgImage!).clampedToExtent().applyingGaussianBlur(sigma: s.width / 45).cropped(to: CGRect(origin: .zero, size: s)) : nil
                    let sf = sfondo.flatMap { CIContext().createCGImage($0, from: $0.extent) }
                    let i = UIGraphicsImageRenderer(size: s, format: f).image { x in
                        (d == .nero ? UIColor.black : .white).setFill(); x.fill(CGRect(origin: .zero, size: s))
                        if let sf { UIImage(cgImage: sf).draw(in: CGRect(origin: .zero, size: s)) }
                        ritaglio.draw(in: CGRect(origin: .zero, size: s))
                    }
                    try await Ritocco.salvaCopia(i, di: a)
                }
                Vibra.riuscito(); fatto = "Salvata in Foto"
            } catch { guaio = error.localizedDescription }
        }
    }
}

/// La scacchiera che indica la trasparenza.
private struct Scacchi: View {
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(white: 0.93)))
            let l: CGFloat = 12
            var p = Path()
            for r in 0...Int(s.height / l) { for k in 0...Int(s.width / l) where (r + k) % 2 == 0 { p.addRect(CGRect(x: CGFloat(k) * l, y: CGFloat(r) * l, width: l, height: l)) } }
            c.fill(p, with: .color(Color(white: 0.82)))
        }.accessibilityHidden(true)
    }
}
