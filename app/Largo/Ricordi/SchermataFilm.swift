import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import Nucleo

struct SchermataFilm: View {
    var mese: Mese
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var momenti: [String] = []
    @State private var esclusi = Set<String>()
    @State private var brano = Brano.compresi.first
    @State private var film: URL?
    @State private var quota = 0.0
    @State private var lettore = AVPlayer()
    @State private var gira = false
    @State private var versione = 0
    @State private var scegliMusica = false
    @State private var scegliMomenti = false
    @State private var guaio: String?
    @State private var fatto: String?
    @State private var salva = false

    private var usati: [String] { momenti.filter { !esclusi.contains($0) } }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if film != nil {
                    VistaLettore(lettore: lettore).contentShape(.rect).onTapGesture { suona() }.accessibilityLabel("Film").accessibilityIdentifier("film")
                    if !gira { Image(systemName: "play.fill").font(.system(size: 52)).sopraFoto().allowsHitTesting(false) }
                } else {
                    Foto(id: usati.first, scala: 0.15).blur(radius: 30, opaque: true).ignoresSafeArea().opacity(0.4)
                    VStack(spacing: 14) { ProgressView(value: quota).tint(.white).frame(width: 200); Text("Monto \(usati.count) momenti").font(.subheadline) }.foregroundStyle(.white)
                }
            }
            .safeAreaBar(edge: .bottom) {
                HStack(spacing: 10) {
                    Menu {
                        Picker("Musica", selection: Binding(get: { brano }, set: { brano = $0; versione += 1 })) {
                            ForEach(Brano.compresi) { b in Text(b.nome).tag(Optional(b)) }
                            if let b = brano, !Brano.compresi.contains(b) { Text(b.nome).tag(Optional(b)) }
                            Text("Senza musica").tag(Optional<Brano>.none)
                        }
                        Button("Scegli da File", systemImage: "folder") { scegliMusica = true }
                    } label: { Label("Musica", systemImage: "music.note") }
                    Button("Momenti", systemImage: "square.grid.2x2") { lettore.pause(); gira = false; scegliMomenti = true }
                    Spacer()
                    if let film {
                        ShareLink(item: film) { Label("Condividi", systemImage: "square.and.arrow.up") }
                        Button("Salva in Foto", systemImage: "square.and.arrow.down") { salvaFilm(film) }.disabled(salva).accessibilityIdentifier("salva-film")
                    }
                }
                .labelStyle(.iconOnly).font(.title3).foregroundStyle(.white).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).padding(.horizontal, Misure.margine).padding(.vertical, 8)
            }
            .navigationTitle("\(Formati.mese(mese.mese)) \(String(mese.anno))").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.tint(.primary) } }
        }
        .environment(\.colorScheme, .dark).tint(.white)
        .task(id: versione) { await monta() }
        .task { for await _ in NotificationCenter.default.notifications(named: AVPlayerItem.didPlayToEndTimeNotification) { gira = false; await lettore.seek(to: .zero) } }
        .onDisappear { lettore.pause(); if let film { try? FileManager.default.removeItem(at: film.deletingLastPathComponent()) } }
        .fileImporter(isPresented: $scegliMusica, allowedContentTypes: [.audio]) { if case let .success(u) = $0 { brano = Brano(nome: u.deletingPathExtension().lastPathComponent, url: u); versione += 1 } }
        .sheet(isPresented: $scegliMomenti) { SceltaMomenti(momenti: momenti, esclusi: esclusi) { n in if n != esclusi { esclusi = n; versione += 1 } } }
        .alert("Film non riuscito", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") { if film == nil { esci() } } } message: { Text(guaio ?? "") }
        .alert(fatto ?? "", isPresented: Binding(get: { fatto != nil }, set: { if !$0 { fatto = nil } })) { Button("OK") {} }
    }

    private func suona() {
        gira.toggle()
        if gira { lettore.play() } else { lettore.pause() }
    }

    private func monta() async {
        lettore.pause(); gira = false; quota = 0
        if let film { try? FileManager.default.removeItem(at: film.deletingLastPathComponent()) }
        film = nil
        UIApplication.shared.isIdleTimerDisabled = true; libreria.precedenze += 1
        defer { UIApplication.shared.isIdleTimerDisabled = false; libreria.precedenze -= 1 }
        let analisi = libreria.archivio.analisi
        if momenti.isEmpty {
            let v = (libreria.fasce.first { $0.mese == mese }?.voci ?? []).filter { libreria.decisioni.scelta($0) != .elimina }.compactMap { libreria.voce($0) }
            momenti = await Task.detached(priority: .userInitiated) { Montaggio.scegli(v, analisi, quante: 26) }.value
        }
        let voci = usati.compactMap { libreria.voce($0) }
        guard voci.count >= 3 else { guaio = "Servono almeno tre momenti."; return }
        let b = brano, asset = libreria.asset, t = (Formati.mese(mese.mese), String(mese.anno))
        do {
            let u = try await Task.detached(priority: .userInitiated) {
                let s = try b.map { try Regista.ascolta($0.url) }
                return try await Regista.monta(Regista.progetta(voci, battiti: s?.battiti ?? []), asset: asset, analisi: analisi, titolo: t, suono: s) { q in Task { @MainActor in quota = q } }
            }.valoreAnnullabile
            film = u
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            lettore.replaceCurrentItem(with: AVPlayerItem(url: u))
            lettore.play(); gira = true
        } catch is CancellationError {} catch { guaio = error.localizedDescription }
    }

    private func salvaFilm(_ u: URL) {
        salva = true
        Task {
            defer { salva = false }
            do { _ = try await Archivista.salva(video: u, come: nil); Vibra.riuscito(); fatto = "Film salvato in Foto" } catch { guaio = error.localizedDescription }
        }
    }
}

extension Task where Failure == Error {
    /// Il risultato di un lavoro staccato, che si ferma se si ferma chi lo aspetta.
    var valoreAnnullabile: Success { get async throws { try await withTaskCancellationHandler { try await value } onCancel: { cancel() } } }
}

private struct SceltaMomenti: View {
    var momenti: [String]
    @State var esclusi: Set<String>
    var fine: (Set<String>) -> Void
    @Environment(\.dismiss) private var esci

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Misure.fessura), count: 3), spacing: Misure.fessura) {
                    ForEach(momenti, id: \.self) { id in
                        Casella(id: id, segnata: !esclusi.contains(id), simbolo: "checkmark", colore: .blue) { if esclusi.remove(id) == nil { esclusi.insert(id) } }
                    }
                }
            }
            .navigationTitle("\(momenti.count - esclusi.count) momenti").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { esci() } }
                ToolbarItem(placement: .confirmationAction) { Button("Fatto") { fine(esclusi); esci() }.disabled(momenti.count - esclusi.count < 3) }
            }
        }
    }
}
