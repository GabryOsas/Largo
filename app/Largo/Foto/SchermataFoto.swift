import SwiftUI
import Nucleo

/// La casa: i ricordi di oggi, due modi veloci per cominciare, gli album e tutti i mesi.
struct SchermataFoto: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(Preferenze.self) private var prefs
    @Environment(\.dynamicTypeSize) private var corpo
    @State private var daCapo: Fascia?

    var body: some View {
        @Bindable var guida = guida
        NavigationStack {
            Group {
                if libreria.pronta, libreria.tutte.isEmpty {
                    ContentUnavailableView("Nessuna foto", systemImage: "photo.on.rectangle", description: Text(libreria.permesso == .limitato ? "Scegli quali foto mostrare a Largo in Impostazioni." : "Le foto che scatti appariranno qui."))
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            VStack(spacing: Misure.spazio) {
                                Oggi(spazio: spazio)
                                scorciatoie
                                if !libreria.dopo.isEmpty { sospese }
                                if libreria.permesso == .limitato { Limitato() }
                            }.padding(.horizontal, Misure.margine).padding(.top, 8)
                            if !libreria.album.isEmpty { album }
                            mesi
                        }.padding(.bottom, 24)
                    }
                    .accessibilityIdentifier("casa")
                }
            }
            .navigationTitle("Foto").toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { guida.impostazioni = true } label: { Label("Impostazioni", systemImage: "gearshape") }.tint(.primary).accessibilityIdentifier("impostazioni")
                }
            }
            .navigationDestination(for: Tutti.self) { _ in TuttiGliAlbum(spazio: spazio) }
        }
    }

    private struct Tutti: Hashable {}

    private func apri(_ o: Mazzo.Origine) { guida.mazzo = Mazzo(o, libreria) }

    // MARK: Per cominciare

    private var scorciatoie: some View {
        let disposte = corpo.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Misure.spazio)) : AnyLayout(HStackLayout(spacing: Misure.spazio))
        return disposte {
            scorciatoia("Recenti", libreria.recenti.isEmpty ? "Tutto visto" : "\(Formati.numero(libreria.recenti.count)) da vedere", libreria.recenti.first ?? libreria.voci.first?.id) { apri(.recenti) }
                .matchedTransitionSource(id: "recenti", in: spazio).accessibilityIdentifier("recenti")
            scorciatoia("A caso", "30 per volta", casuale) { apri(.caso) }
                .matchedTransitionSource(id: "caso", in: spazio).accessibilityIdentifier("caso")
        }
    }

    private func scorciatoia(_ t: String, _ s: String, _ copertina: String?, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) {
            CartaFoto(copertina: copertina, velo: 0.78) { VStack(alignment: .leading, spacing: 1) { Text(t).font(.title3.bold()); Text(s).font(.subheadline) }.lineLimit(1).minimumScaleFactor(0.8) }.frame(height: 136)
        }.buttonStyle(Premuta())
    }

    private var sospese: some View {
        Button { apri(.dopo) } label: {
            HStack(spacing: 14) {
                Miniatura(id: libreria.dopo.last)
                VStack(alignment: .leading, spacing: 1) { Text("Da decidere").font(.headline); Text("\(Formati.quanti(libreria.dopo.count, "foto messa", "foto messe")) da parte").font(.subheadline).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(12).background(Color(.secondarySystemBackground), in: .rect(cornerRadius: Misure.angolo, style: .continuous)).contentShape(.rect)
        }.buttonStyle(Premuta()).matchedTransitionSource(id: "dopo", in: spazio).accessibilityIdentifier("da-decidere")
    }

    /// Cambia una volta al giorno, non a ogni ridisegno.
    private var casuale: String? {
        guard !libreria.voci.isEmpty else { return nil }
        let k = Int(Date().timeIntervalSince1970 / 86_400) &* 7919
        let buone = libreria.fasce.compactMap(\.copertina)
        return buone.isEmpty ? libreria.voci[k % libreria.voci.count].id : buone[k % buone.count]
    }

    // MARK: Album

    private var album: some View {
        VStack(alignment: .leading, spacing: 12) {
            TitoloSezione("Album") {
                if libreria.album.count > 3 { NavigationLink("Mostra tutti", value: Tutti()).font(.body).accessibilityIdentifier("tutti-album") }
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Misure.spazio) {
                    ForEach(libreria.album.prefix(12)) { a in
                        Button { apri(.album(a.id, a.titolo)) } label: { Tessera(copertina: a.copertina, nome: a.titolo, sotto: Formati.numero(a.quante)).frame(width: corpo.isAccessibilitySize ? 190 : 142) }
                            .buttonStyle(Premuta()).matchedTransitionSource(id: a.id, in: spazio)
                    }
                }.scrollTargetLayout()
            }
            .scrollIndicators(.hidden).contentMargins(.horizontal, Misure.margine, for: .scrollContent).scrollTargetBehavior(.viewAligned)
        }.padding(.top, 32)
    }

    // MARK: Mesi

    private var ordinate: [Fascia] {
        switch prefs.ordineMesi {
        case .data: libreria.fasce
        case .peso: libreria.fasce.sorted { ($0.finita ? 0 : 1, $0.byte, $0.mese) > ($1.finita ? 0 : 1, $1.byte, $1.mese) }
        case .numero: libreria.fasce.sorted { ($0.finita ? 0 : 1, $0.voci.count, $0.mese) > ($1.finita ? 0 : 1, $1.voci.count, $1.mese) }
        }
    }

    @ViewBuilder private var mesi: some View {
        @Bindable var prefs = prefs
        TitoloSezione("Mesi") {
            Menu {
                Picker("Ordina i mesi", selection: $prefs.ordineMesi.animation(.quieta)) {
                    Text("Per data").tag(Preferenze.Ordine.data); Text("Per spazio occupato").tag(Preferenze.Ordine.peso); Text("Per numero di foto").tag(Preferenze.Ordine.numero)
                }.pickerStyle(.inline)
                Picker("Dentro il mese", selection: $prefs.primaLeVecchie) { Text("Dalla più vecchia").tag(true); Text("Dalla più recente").tag(false) }.pickerStyle(.inline)
            } label: {
                HStack(spacing: 4) { Text(prefs.ordineMesi == .data ? "Per data" : prefs.ordineMesi == .peso ? "Per spazio" : "Per numero"); Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)) }
            }.accessibilityIdentifier("ordina")
        }.padding(.top, 32)
        if prefs.ordineMesi == .data {
            let anni = Dictionary(grouping: ordinate, by: \.mese.anno)
            ForEach(anni.keys.sorted(by: >), id: \.self) { a in
                let f = anni[a] ?? []
                HStack(alignment: .firstTextBaseline) {
                    Text(String(a)).font(.headline)
                    Spacer()
                    Text("\(Formati.numero(f.reduce(0) { $0 + $1.voci.count })) foto, \(Peso.testo(f.reduce(0) { $0 + $1.byte }, esatto: f.allSatisfy(\.pesoEsatto)))").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, Misure.margine).padding(.top, a == anni.keys.max() ? 14 : 30).padding(.bottom, 10)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                griglia(f, conAnno: false)
            }
        } else { griglia(ordinate, conAnno: true).padding(.top, 14) }
    }

    private func griglia(_ f: [Fascia], conAnno: Bool) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Misure.spazio, alignment: .top), count: corpo.isAccessibilitySize ? 1 : 2), spacing: 20) {
            ForEach(f) { fascia($0, conAnno: conAnno) }
        }.padding(.horizontal, Misure.margine)
    }

    private func fascia(_ f: Fascia, conAnno: Bool) -> some View {
        let n = f.voci.count
        return Button { if f.finita { daCapo = f } else { apri(.mese(f.mese)) } } label: {
            Tessera(copertina: f.copertina, nome: Formati.mese(f.mese.mese) + (conAnno ? " \(String(f.mese.anno))" : ""),
                    sotto: f.finita ? "Finito" : f.decise > 0 ? "Restano \(Formati.numero(n - f.decise)) di \(Formati.numero(n))" : "\(Formati.numero(n)) foto, \(Formati.byte(f.byte))",
                    avanzamento: f.decise > 0 ? f.avanzamento : nil, finita: f.finita)
        }
        .buttonStyle(Premuta())
        .matchedTransitionSource(id: f.id, in: spazio)
        .accessibilityIdentifier("mese-\(f.id)")
        // La domanda nasce dal mese toccato, non dal centro dello schermo.
        .confirmationDialog("\(Formati.mese(f.mese.mese)) \(String(f.mese.anno)) è finito", isPresented: Binding(get: { daCapo?.id == f.id }, set: { if !$0 { daCapo = nil } }), titleVisibility: .visible) {
            Button("Riguarda dall'inizio") { libreria.riapri(f.voci); apri(.mese(f.mese)) }
        } message: { Text("Le scelte fatte su questo mese ripartono da zero. Nessuna foto viene eliminata.") }
    }
}

// MARK: Pezzi

/// La prima cosa che si vede: le foto scattate oggi negli anni passati.
private struct Oggi: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida

    private var copertina: String? { Raccolte.copertina(libreria.giorno.flatMap(\.voci), libreria.archivio.analisi) ?? libreria.fasce.first?.copertina }

    var body: some View {
        let quante = libreria.giorno.reduce(0) { $0 + $1.voci.count }
        Button { guida.mazzo = Mazzo(quante > 0 ? .giorno : .caso, libreria) } label: {
            CartaFoto(copertina: copertina) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Date().giornoMese).font(.subheadline.weight(.semibold))
                        Text(quante > 0 ? "In questo giorno" : "Oggi nessun ricordo").largo(27, .heavy).lineLimit(1).minimumScaleFactor(0.6)
                        Text(sotto(quante)).font(.subheadline)
                    }
                    Spacer(minLength: 0)
                    if libreria.serieAttuale > 0 {
                        Label(Formati.numero(libreria.serieAttuale), systemImage: "flame.fill").labelStyle(.titleAndIcon).font(.title3.bold()).monospacedDigit().opacity(libreria.giornoFatto ? 1 : 0.7)
                            .accessibilityLabel("Serie di \(libreria.serieAttuale) giorni")
                    }
                }.lineLimit(1).minimumScaleFactor(0.7).padding(4)
            }.frame(height: 390)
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
            Button("Mostra tutte") { if let u = URL(string: UIApplication.openSettingsURLString) { apri(u) } }.font(.subheadline.weight(.semibold))
        }.padding(16).background(Color(.secondarySystemBackground), in: .rect(cornerRadius: Misure.angolo, style: .continuous))
    }
}

private struct TuttiGliAlbum: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                let miei = libreria.album.filter { !$0.sistema }, tipi = libreria.album.filter(\.sistema)
                if !miei.isEmpty { TitoloSezione("I tuoi album"); griglia(miei) }
                if !tipi.isEmpty { TitoloSezione("Per tipo").padding(.top, miei.isEmpty ? 0 : 20); griglia(tipi) }
            }.padding(.vertical, 12)
        }
        .navigationTitle("Album").navigationBarTitleDisplayMode(.inline)
    }

    private func griglia(_ a: [Album]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Misure.spazio, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 20) {
            ForEach(a) { x in
                Button { guida.mazzo = Mazzo(.album(x.id, x.titolo), libreria) } label: { Tessera(copertina: x.copertina, nome: x.titolo, sotto: Formati.numero(x.quante)) }
                    .buttonStyle(Premuta()).matchedTransitionSource(id: x.id, in: spazio)
            }
        }.padding(.horizontal, Misure.margine)
    }
}
