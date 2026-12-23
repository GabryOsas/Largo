import SwiftUI
import Nucleo

/// Una categoria in griglia, divisa per mese: scegli tu che cosa eliminare, oppure scorri una foto alla volta.
struct SchermataGriglia: View {
    var categoria: Categoria
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.dismiss) private var esci
    @State private var scelte = Set<String>()
    @State private var lavora = false
    @State private var guaio: String?
    @State private var esito: Libreria.Pulizia?
    @State private var comprimi: [String]?
    @State private var progresso: (fatte: Int, totale: Int)?
    @State private var liberati: Int64?

    private var pesanti: Bool { categoria == .video || categoria == .registrazioni }

    var body: some View {
        let voci = libreria.inventario[categoria].voci
        let s = voci.filter(scelte.contains)
        ScrollView {
            if voci.isEmpty {
                ContentUnavailableView("Tutto a posto", systemImage: "checkmark", description: Text("Qui non c'è più niente da rivedere.")).padding(.top, 120)
            } else {
                if let t = spiegazione { Text(t).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 6).padding(.bottom, 14) }
                if pesanti || categoria == .live { griglia(voci) } else {
                    LazyVStack(spacing: 0) {
                        ForEach(sezioni(voci), id: \.titolo) { x in
                            HStack {
                                Text(x.titolo).font(.headline)
                                Spacer()
                                let tutte = x.voci.allSatisfy(scelte.contains)
                                Button(tutte ? "Deseleziona" : "Seleziona") { withAnimation(.quieta) { if tutte { scelte.subtract(x.voci) } else { scelte.formUnion(x.voci) } } }.font(.subheadline)
                            }.padding(.horizontal, Misure.margine).padding(.top, 20).padding(.bottom, 10)
                            griglia(x.voci)
                        }
                    }
                }
            }
        }
        .safeAreaBar(edge: .bottom) { if !voci.isEmpty { piede(voci, s) } }
        .navigationTitle(categoria.titolo).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !voci.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { Button(scelte.count == voci.count ? "Nessuna" : "Tutte") { withAnimation(.quieta) { scelte = scelte.count == voci.count ? [] : Set(voci) } }.accessibilityIdentifier("tutte") }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .fullScreenCover(item: $esito) { e in Fatto(pulizia: e) { esito = nil; if libreria.inventario[categoria].vuota { esci() } } }
        .sheet(isPresented: Binding(get: { comprimi != nil }, set: { if !$0 { comprimi = nil } })) { if let c = comprimi { SchermataComprimi(ids: c) } }
        .alert("Operazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        .alert("Fatto", isPresented: Binding(get: { liberati != nil }, set: { if !$0 { liberati = nil } })) { Button("OK") {} } message: { Text("Ora sono foto normali e pesano \(Formati.byte(liberati ?? 0)) in meno. Le Live Photo originali sono in Eliminati di recente.") }
    }

    private var spiegazione: String? {
        switch categoria {
        case .difettose: "Sfocate, troppo buie, troppo chiare o senza soggetto."
        case .ricevute: "Arrivate da chat, siti e altre app. Riconosciute dal nome del file."
        case .servizio: "Scontrini, documenti, lavagne e altre foto fatte per ricordare qualcosa."
        case .live: "La foto resta, con data, luogo e album. Se ne va solo il breve video. Le preferite e quelle modificate non compaiono."
        case .proposte: "Somigliano a quelle che hai eliminato finora. Controllale: è un suggerimento, non una scelta."
        default: nil
        }
    }

    private func griglia(_ v: [String]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Misure.fessura), count: pesanti ? 2 : 3), spacing: Misure.fessura) {
            ForEach(v, id: \.self) { id in
                Casella(id: id, segnata: scelte.contains(id), etichetta: etichetta(id), simbolo: "checkmark", colore: .accentoScelta, sbiadisce: false) {
                    Vibra.tieni()
                    if scelte.remove(id) == nil { scelte.insert(id) }
                }
            }
        }
    }

    private func etichetta(_ id: String) -> String? {
        guard let v = libreria.voce(id) else { return nil }
        return switch categoria {
        case .video, .registrazioni: "\(v.testoPeso), \(Formati.durata(v.durata))"
        case .live: Formati.byte(v.movimento)
        case .difettose: libreria.analisi(id)?.difetto?.rawValue
        default: nil
        }
    }

    private func sezioni(_ v: [String]) -> [(titolo: String, voci: [String])] {
        var ordine: [String] = [], g: [String: [String]] = [:]
        for id in v {
            let t = libreria.voce(id)?.data.map { d in let c = libreria.calendario.dateComponents([.year, .month], from: d); return "\(Formati.mese(c.month!)) \(c.year!)" } ?? "Senza data"
            if g[t] == nil { ordine.append(t) }
            g[t, default: []].append(id)
        }
        return ordine.map { ($0, g[$0]!) }
    }

    @ViewBuilder private func piede(_ voci: [String], _ s: [String]) -> some View {
        let n = libreria.conta(s), p = libreria.peso(s)
        VStack(spacing: 10) {
            if let progresso {
                ProgressView(value: Double(progresso.fatte), total: Double(max(1, progresso.totale))).tint(.primary)
                Text("\(progresso.fatte) di \(progresso.totale)").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            } else if categoria == .live {
                let b = s.reduce(Int64(0)) { $0 + (libreria.voce($1)?.movimento ?? 0) }
                PulsanteGrande(s.isEmpty ? "Scegli le Live Photo" : "Togli il movimento, \(Formati.byte(b))", lavora: lavora) { fermaLive(s) }.disabled(s.isEmpty)
            } else if s.isEmpty {
                PulsanteGrande("Scorrile una alla volta") { guida.mazzo = Mazzo(.categoria(categoria), libreria) }.accessibilityIdentifier("scorri-categoria")
            } else {
                HStack(spacing: 10) {
                    if pesanti { PulsanteGrande("Comprimi") { comprimi = s }.accessibilityIdentifier("comprimi") }
                    PulsanteGrande(pesanti ? "Elimina \(s.count)" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video))", ruolo: .destructive, lavora: lavora) { elimina(s) }.accessibilityIdentifier("griglia-elimina")
                }
                Text(Peso.testo(p.byte, esatto: p.esatto)).font(.footnote.weight(.medium)).foregroundStyle(.secondary).contentTransition(.numericText())
            }
        }.padding(.horizontal, Misure.margine).padding(.vertical, 10)
    }

    private func elimina(_ ids: [String]) {
        lavora = true
        Task {
            defer { lavora = false }
            do { if let p = try await libreria.elimina(ids) { Vibra.riuscito(); scelte = []; esito = p } } catch { guaio = error.localizedDescription }
        }
    }

    private func fermaLive(_ ids: [String]) {
        lavora = true; progresso = (0, ids.count)
        Task {
            defer { lavora = false; progresso = nil }
            do {
                let b = try await LiveInFoto.converti(ids.compactMap { libreria.asset[$0] }) { progresso = ($0, ids.count) }
                guard b > 0 else { return }
                Preferenze.condivise.totali.compressi += b
                Vibra.riuscito(); scelte = []; liberati = b
            } catch { guaio = error.localizedDescription }
        }
    }
}

extension Color {
    /// Blu di sistema: in iOS è il colore delle selezioni nelle griglie di foto.
    static let accentoScelta = Color(.systemBlue)
}
