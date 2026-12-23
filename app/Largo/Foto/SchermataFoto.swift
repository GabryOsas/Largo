import PhotosUI
import SwiftUI
import Nucleo

/// La casa: ogni raccolta è una fascia a tutta larghezza, alta quanto pesa.
struct SchermataFoto: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(Preferenze.self) private var prefs
    private enum Vista: String, CaseIterable { case mesi = "Mesi", album = "Album" }
    @State private var vista = Vista.mesi
    @State private var daCapo: Fascia?

    var body: some View {
        @Bindable var prefs = prefs
        @Bindable var guida = guida
        NavigationStack {
            Group {
                if libreria.pronta, libreria.tutte.isEmpty {
                    ContentUnavailableView("Nessuna foto", systemImage: "photo.on.rectangle", description: Text(libreria.permesso == .limitato ? "Scegli quali foto mostrare a Largo in Impostazioni." : "Le foto che scatti appariranno qui."))
                } else {
                    ZStack {
                        if vista == .mesi {
                            ScrollView {
                                LazyVStack(spacing: Misure.fessura) {
                                    Eroe(spazio: spazio)
                                    if libreria.permesso == .limitato { Limitato() }
                                    mesi
                                }.padding(.bottom, 24)
                            }
                            .ignoresSafeArea(.container, edges: .top)
                            .accessibilityIdentifier("casa")
                        } else {
                            ScrollView { LazyVStack(spacing: Misure.fessura) { GrigliaAlbum(spazio: spazio) }.padding(.bottom, 24) }
                        }
                    }
                    .scrollEdgeEffectStyle(.soft, for: .top)
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Vista", selection: $vista.animation(.quieta)) { ForEach(Vista.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).fixedSize()
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Ordina i mesi", selection: $prefs.ordineMesi.animation(.quieta)) {
                            Text("Per data").tag(Preferenze.Ordine.data); Text("Per spazio occupato").tag(Preferenze.Ordine.peso); Text("Per numero di foto").tag(Preferenze.Ordine.numero)
                        }.pickerStyle(.inline)
                        Picker("Dentro il mese", selection: $prefs.primaLeVecchie) { Text("Dalla più vecchia").tag(true); Text("Dalla più recente").tag(false) }.pickerStyle(.inline)
                    } label: { Label("Ordina", systemImage: "arrow.up.arrow.down") }
                        .disabled(vista == .album)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { guida.impostazioni = true } label: { Label("Impostazioni", systemImage: "gearshape") }.accessibilityIdentifier("impostazioni")
                }
            }
            .toolbarTitleDisplayMode(.inline)
            // Sotto i pulsanti ci sono sempre fotografie: chiari sullo scuro si leggono su tutte.
            .toolbarColorScheme(vista == .mesi ? .dark : nil, for: .navigationBar)
        }
        .confirmationDialog(daCapo.map { "\(Formati.mese($0.mese.mese)) \($0.mese.anno) è finito" } ?? "", isPresented: Binding(get: { daCapo != nil }, set: { if !$0 { daCapo = nil } }), titleVisibility: .visible, presenting: daCapo) { f in
            Button("Riguarda dall'inizio") { libreria.riapri(f.voci); apri(.mese(f.mese)) }
        } message: { _ in Text("Le scelte fatte su questo mese ripartono da zero. Nessuna foto viene eliminata.") }
    }

    private func apri(_ o: Mazzo.Origine) { guida.mazzo = Mazzo(o, libreria) }

    // MARK: Mesi

    private var ordinate: [Fascia] {
        switch prefs.ordineMesi {
        case .data: libreria.fasce
        case .peso: libreria.fasce.sorted { ($0.finita ? 0 : 1, $0.byte, $0.mese) > ($1.finita ? 0 : 1, $1.byte, $1.mese) }
        case .numero: libreria.fasce.sorted { ($0.finita ? 0 : 1, $0.voci.count, $0.mese) > ($1.finita ? 0 : 1, $1.voci.count, $1.mese) }
        }
    }

    @ViewBuilder private var mesi: some View {
        HStack(spacing: Misure.fessura) {
            Mezza(titolo: "Recenti", sotto: libreria.recenti.isEmpty ? "Tutto visto" : "\(Formati.numero(libreria.recenti.count)) negli ultimi 30 giorni", copertina: libreria.recenti.first ?? libreria.voci.first?.id) { apri(.recenti) }
                .matchedTransitionSource(id: "recenti", in: spazio).accessibilityIdentifier("recenti")
            Mezza(titolo: "A caso", sotto: "30 da tutta la libreria", copertina: casuale) { apri(.caso) }
                .matchedTransitionSource(id: "caso", in: spazio).accessibilityIdentifier("caso")
        }
        if !libreria.dopo.isEmpty {
            Button { apri(.dopo) } label: {
                Striscia(copertina: libreria.dopo.last, altezza: 72) {
                    HStack(alignment: .firstTextBaseline) { Text("Da decidere").font(.largo(.title3)); Spacer(); Text(Formati.numero(libreria.dopo.count)).font(.largo(.title3)).monospacedDigit() }
                }
            }.buttonStyle(Premuta()).matchedTransitionSource(id: "dopo", in: spazio).accessibilityIdentifier("da-decidere")
        }
        let massimo = max(1, libreria.fasce.map(\.byte).max() ?? 1)
        if prefs.ordineMesi == .data {
            let anni = Dictionary(grouping: ordinate, by: \.mese.anno)
            ForEach(anni.keys.sorted(by: >), id: \.self) { a in
                TitoloAnno(anno: a, fasce: anni[a] ?? [])
                ForEach(anni[a] ?? []) { fascia($0, massimo, conAnno: false) }
            }
        } else {
            Color.clear.frame(height: 18)
            ForEach(ordinate) { fascia($0, massimo, conAnno: true) }
        }
    }

    /// Cambia una volta al giorno, non a ogni ridisegno.
    private var casuale: String? {
        guard !libreria.voci.isEmpty else { return nil }
        let k = Int(Date().timeIntervalSince1970 / 86_400) &* 7919
        let buone = libreria.fasce.compactMap(\.copertina)
        return buone.isEmpty ? libreria.voci[k % libreria.voci.count].id : buone[k % buone.count]
    }

    private func fascia(_ f: Fascia, _ massimo: Int64, conAnno: Bool) -> some View {
        Button { if f.finita { daCapo = f } else { apri(.mese(f.mese)) } } label: { FasciaMese(fascia: f, massimo: massimo, conAnno: conAnno) }
            .buttonStyle(Premuta())
            .matchedTransitionSource(id: f.id, in: spazio)
            .accessibilityIdentifier("mese-\(f.id)")
    }
}

// MARK: Pezzi

/// Foto a tutta larghezza con il testo in basso, leggibile su qualunque immagine.
struct Striscia<T: View>: View {
    var copertina: String?
    var altezza: CGFloat
    var grigia = false
    @ViewBuilder var testo: T
    var body: some View {
        Foto(id: copertina).frame(height: altezza).saturation(grigia ? 0 : 1)
            .overlay { if grigia { Color.black.opacity(0.35) } else { Velo(forza: altezza < 100 ? 0.7 : 0.6) } }
            .overlay(alignment: .bottom) { testo.sopraFoto().lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, Misure.margine).padding(.bottom, grigia ? 0 : 13).frame(maxWidth: .infinity, maxHeight: grigia ? .infinity : nil) }
            .contentShape(.rect)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

private struct FasciaMese: View {
    var fascia: Fascia
    var massimo: Int64
    var conAnno: Bool
    @Environment(\.dynamicTypeSize) private var corpo

    private var altezza: CGFloat {
        let base: CGFloat = corpo.isAccessibilitySize ? 128 : 76
        return fascia.finita ? base * 0.72 : base + 118 * CGFloat(Double(fascia.byte) / Double(massimo)).squareRoot()
    }

    var body: some View {
        let nome = Formati.mese(fascia.mese.mese) + (conAnno ? " \(String(fascia.mese.anno))" : "")
        Striscia(copertina: fascia.copertina, altezza: altezza, grigia: fascia.finita) {
            if fascia.finita {
                HStack { Text(nome).font(.largo(.headline)).strikethrough(); Spacer(); Text("Finito").font(.subheadline) }.opacity(0.85)
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(nome).font(.largo(.title2, .heavy))
                        Text("\(Formati.numero(fascia.voci.count)) foto, \(Peso.testo(fascia.byte, esatto: fascia.pesoEsatto))").font(.subheadline)
                    }
                    Spacer(minLength: 0)
                    if fascia.decise > 0 { Text("Restano \(Formati.numero(fascia.voci.count - fascia.decise))").font(.subheadline.weight(.semibold)).contentTransition(.numericText()) }
                }
            }
        }
        // Quanto manca, lungo il bordo inferiore.
        .overlay(alignment: .bottomLeading) {
            if !fascia.finita, fascia.decise > 0 { GeometryReader { g in Color.white.frame(width: max(4, g.size.width * fascia.avanzamento), height: 3).frame(maxHeight: .infinity, alignment: .bottom) }.accessibilityHidden(true) }
        }
        .animation(.quieta, value: fascia)
    }
}

private struct TitoloAnno: View {
    var anno: Int
    var fasce: [Fascia]
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(String(anno)).font(.largo(.title, .heavy))
            Spacer()
            Text("\(Formati.numero(fasce.reduce(0) { $0 + $1.voci.count })) foto, \(Peso.testo(fasce.reduce(0) { $0 + $1.byte }, esatto: fasce.allSatisfy(\.pesoEsatto)))").font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.horizontal, Misure.margine).padding(.top, 30).padding(.bottom, 10)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

private struct Mezza: View {
    var titolo: String, sotto: String
    var copertina: String?
    var azione: () -> Void
    @Environment(\.dynamicTypeSize) private var corpo
    var body: some View {
        Button(action: azione) {
            Foto(id: copertina).frame(height: corpo.isAccessibilitySize ? 170 : 136).overlay { Velo(forza: 0.65) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 1) { Text(titolo).font(.largo(.title3, .heavy)); Text(sotto).font(.footnote) }
                        .sopraFoto().lineLimit(corpo.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.7).padding(.leading, Misure.margine).padding(.trailing, 8).padding(.bottom, 13)
                }.contentShape(.rect).accessibilityElement(children: .combine)
        }.buttonStyle(Premuta())
    }
}

/// La prima cosa che si vede: le foto scattate oggi negli anni passati.
private struct Eroe: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(Preferenze.self) private var prefs
    private let altezza: CGFloat = 400

    private var copertina: String? {
        if let c = Raccolte.copertina(libreria.giorno.flatMap(\.voci), libreria.archivio.analisi) { return c }
        return libreria.fasce.first?.copertina
    }

    var body: some View {
        let quante = libreria.giorno.reduce(0) { $0 + $1.voci.count }
        Button { guida.mazzo = Mazzo(quante > 0 ? .giorno : .caso, libreria) } label: {
            Foto(id: copertina).frame(height: altezza)
                .overlay { Velo(forza: 0.62) }
                .visualEffect { c, p in
                    // Tirando verso il basso la foto cresce invece di scoprire il fondo.
                    let y = max(0, p.frame(in: .scrollView).minY)
                    return c.scaleEffect(1 + y / 400, anchor: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .lastTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(Date().giornoMese).font(.subheadline.weight(.semibold))
                            Text(quante > 0 ? "In questo giorno" : "Oggi nessun ricordo").font(.largo(30, .heavy))
                            Text(sotto(quante)).font(.subheadline)
                        }
                        Spacer(minLength: 8)
                        if libreria.serieAttuale > 0 {
                            HStack(spacing: 4) { Image(systemName: "flame.fill"); Text(Formati.numero(libreria.serieAttuale)).monospacedDigit() }
                                .font(.largo(.title3)).opacity(libreria.giornoFatto ? 1 : 0.6)
                                .accessibilityElement().accessibilityLabel("Serie di \(libreria.serieAttuale) giorni")
                        }
                    }
                    .sopraFoto().lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, Misure.margine).padding(.bottom, 18)
                }
                .contentShape(.rect).accessibilityElement(children: .combine)
        }
        .buttonStyle(Premuta())
        .matchedTransitionSource(id: quante > 0 ? "giorno" : "caso-eroe", in: spazio)
        .disabled(libreria.voci.isEmpty)
        .accessibilityIdentifier("giorno")
    }

    private func sotto(_ n: Int) -> String {
        if n == 0 { return "Pescane 30 a caso da tutta la libreria" }
        if libreria.giornoFatto { return "Fatto. Ci rivediamo domani." }
        let anni = libreria.giorno.map(\.anno)
        return "\(Formati.numero(n)) foto " + (anni.count == 1 ? "del \(anni[0])" : "dal \(anni.last!) al \(anni[0])")
    }
}

private struct Limitato: View {
    @Environment(\.openURL) private var apri
    var body: some View {
        HStack(spacing: 12) {
            Text("Largo vede solo le foto che hai scelto.").font(.subheadline)
            Spacer(minLength: 0)
            Button("Mostra tutte") { if let u = URL(string: UIApplication.openSettingsURLString) { apri(u) } }.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
        }.padding(.horizontal, Misure.margine).padding(.vertical, 14)
    }
}

private struct GrigliaAlbum: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida

    var body: some View {
        let miei = libreria.album.filter { !$0.sistema }, tipi = libreria.album.filter(\.sistema)
        if !miei.isEmpty { titolo("I tuoi album"); griglia(miei) }
        if !tipi.isEmpty { titolo("Per tipo"); griglia(tipi) }
        if libreria.album.isEmpty { Text("Gli album creati in Foto appariranno qui.").foregroundStyle(.secondary).padding(.vertical, 60) }
    }

    private func titolo(_ t: String) -> some View {
        Text(t).font(.largo(.title2)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 28).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
    }

    private func griglia(_ a: [Album]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Misure.fessura), GridItem(.flexible())], spacing: Misure.fessura) {
            ForEach(a) { x in
                Button { guida.mazzo = Mazzo(.album(x.id, x.titolo), libreria) } label: {
                    Foto(id: x.copertina).aspectRatio(1, contentMode: .fit).overlay { Velo(forza: 0.6) }
                        .overlay(alignment: .bottomLeading) {
                            VStack(alignment: .leading, spacing: 1) { Text(x.titolo).font(.headline); Text("\(Formati.numero(x.quante)) elementi").font(.footnote) }.sopraFoto().lineLimit(1).padding(14)
                        }.contentShape(.rect).accessibilityElement(children: .combine)
                }.buttonStyle(Premuta()).matchedTransitionSource(id: x.id, in: spazio)
            }
        }
    }
}
