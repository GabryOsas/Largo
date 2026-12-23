import MapKit
import SwiftUI
import Nucleo

struct SchermataRicordi: View {
    private enum Aperta: Identifiable { case film(Mese), anno(Int); var id: String { switch self { case let .film(m): m.id; case let .anno(a): "\(a)" } } }
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @State private var aperta: Aperta?

    /// Mesi con abbastanza materiale per un film.
    private var mesi: [Fascia] { libreria.fasce.filter { $0.voci.count >= 6 } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let f = mesi.first {
                        Button { aperta = .film(f.mese) } label: {
                            CartaFoto(copertina: f.copertina) {
                                HStack(alignment: .bottom, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) { Text("Il film di \(Formati.mese(f.mese.mese).minuscola)").font(.largo(26, .heavy)); Text("I momenti migliori, a tempo di musica").font(.subheadline) }.lineLimit(1).minimumScaleFactor(0.7)
                                    Spacer(minLength: 0); Image(systemName: "play.fill").font(.title2)
                                }.padding(4)
                            }.frame(height: 300)
                        }.buttonStyle(Premuta()).padding(.horizontal, Misure.margine).accessibilityIdentifier("film-ultimo")
                    }
                    if mesi.count > 1 {
                        TitoloSezione("Altri film").padding(.top, 32).padding(.bottom, 12)
                        ScrollView(.horizontal) {
                            LazyHStack(alignment: .top, spacing: Misure.spazio) {
                                ForEach(mesi.dropFirst()) { f in
                                    Button { aperta = .film(f.mese) } label: { Tessera(copertina: f.copertina, nome: Formati.mese(f.mese.mese), sotto: String(f.mese.anno)).frame(width: 142) }.buttonStyle(Premuta())
                                }
                            }.scrollTargetLayout()
                        }.scrollIndicators(.hidden).contentMargins(.horizontal, Misure.margine, for: .scrollContent).scrollTargetBehavior(.viewAligned)
                    }
                    if libreria.voci.contains(where: { $0.latitudine != nil }) {
                        TitoloSezione("Mappa").padding(.top, 32).padding(.bottom, 12)
                        NavigationLink { SchermataMappa() } label: {
                            FondoMappa().frame(height: 220).allowsHitTesting(false).accessibilityHidden(true)
                                .clipShape(.rect(cornerRadius: Misure.angolo, style: .continuous)).contentShape(.rect)
                        }.buttonStyle(Premuta()).padding(.horizontal, Misure.margine).accessibilityLabel("Mappa").accessibilityIdentifier("mappa")
                    }
                    let anni = Dictionary(grouping: libreria.fasce, by: \.mese.anno)
                    if !anni.isEmpty {
                        TitoloSezione("Anni").padding(.top, 32).padding(.bottom, 12)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: Misure.spazio, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 20) {
                            ForEach(anni.keys.sorted(by: >), id: \.self) { a in
                                let f = anni[a] ?? []
                                Button { aperta = .anno(a) } label: { Tessera(copertina: f.max { $0.voci.count < $1.voci.count }?.copertina, nome: String(a), sotto: "\(Formati.numero(f.reduce(0) { $0 + $1.voci.count })) foto") }.buttonStyle(Premuta()).accessibilityIdentifier("anno-\(a)")
                            }
                        }.padding(.horizontal, Misure.margine)
                    }
                    if libreria.pronta, libreria.fasce.isEmpty { ContentUnavailableView("Ancora nessun ricordo", systemImage: "photo.stack", description: Text("Film, mappa e riepiloghi nascono dalle tue foto.")).padding(.top, 100) }
                }.padding(.top, 8).padding(.bottom, 24)
            }
            .navigationTitle("Ricordi").toolbarTitleDisplayMode(.inlineLarge)
        }
        .onChange(of: guida.richiamo) { aperta = nil }
        .fullScreenCover(item: $aperta) { a in switch a { case let .film(m): SchermataFilm(mese: m); case let .anno(x): SchermataAnno(anno: x) } }
    }
}

private struct FondoMappa: View {
    @Environment(Libreria.self) private var libreria
    @State private var luoghi: [Luogo] = []
    var body: some View {
        Map(initialPosition: Inquadratura.tutti(luoghi), interactionModes: []) {
            ForEach(luoghi) { l in Annotation("", coordinate: CLLocationCoordinate2D(latitude: l.latitudine, longitude: l.longitudine)) { Foto(id: l.copertina).frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 9, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white, lineWidth: 2) } } }
        }
        .id(luoghi.count)
        .task(id: libreria.edizione) {
            let v = libreria.voci, a = libreria.archivio.analisi
            luoghi = await Task.detached(priority: .utility) { Array(Luoghi.raggruppa(v, gradi: 2.5, analisi: a).prefix(8)) }.value
        }
    }
}

enum Inquadratura {
    /// La zona che contiene i luoghi, con un po' d'aria. Con viaggi in continenti diversi lo schermo non basta e il centro finirebbe nell'oceano:
    /// si parte da dove hai fotografato di più, con quello che c'è intorno.
    static func tutti(_ l: [Luogo]) -> MapCameraPosition { zona(vicini(l)).map { .region($0) } ?? .automatic }

    static func vicini(_ l: [Luogo]) -> [Luogo] {
        guard let casa = l.max(by: { ($0.voci.count, $0.id) < ($1.voci.count, $1.id) }), let intera = zona(l) else { return l }
        if intera.span.longitudeDelta < 70, intera.span.latitudeDelta < 80 { return l }
        return l.filter { abs($0.longitudine - casa.longitudine) < 20 && abs($0.latitudine - casa.latitudine) < 15 }
    }

    static func zona(_ x: [Luogo]) -> MKCoordinateRegion? {
        guard !x.isEmpty else { return nil }
        let la = x.map(\.latitudine), lo = x.map(\.longitudine)
        let (a, b, c, d) = (la.min()!, la.max()!, lo.min()!, lo.max()!)
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (a + b) / 2, longitude: (c + d) / 2), span: MKCoordinateSpan(latitudeDelta: max(0.05, (b - a) * 1.6), longitudeDelta: max(0.05, (d - c) * 1.6)))
    }
}

struct SchermataMappa: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @State private var luoghi: [Luogo] = []
    @State private var scelto: Luogo?
    @State private var nome: String?
    @State private var gradi = 2.0
    @State private var posizione = MapCameraPosition.automatic
    @State private var inquadrata = false
    @State private var riquadro = CGRect.zero
    @State private var registro = ""

    var body: some View { MapReader { cartina($0) } }

    /// Prima vista: tutte le foto vicine a dove scatti di più, con le miniature intere dentro lo schermo. La distanza si corregge guardando dove finiscono davvero.
    private func inquadra(_ l: [Luogo], _ m: MapProxy) async {
        let vicini = Inquadratura.vicini(l)
        guard let z = Inquadratura.zona(vicini) else { return }
        let alto = z.span.latitudeDelta * 111_000, largo = z.span.longitudeDelta * 111_000 * cos(z.center.latitude * .pi / 180)
        var d = max(4_000, max(alto, largo * 2)) / 0.54
        posizione = .camera(MapCamera(centerCoordinate: z.center, distance: d))
        var ferma = 0
        for _ in 0..<10 {
            try? await Task.sleep(for: .milliseconds(200))
            let fuori = vicini.map { v -> Double in
                guard let p = m.convert(CLLocationCoordinate2D(latitude: v.latitudine, longitude: v.longitudine), to: .global) else { return 1.4 }
                return max(abs(p.x - riquadro.midX) / max(60, riquadro.width / 2 - 40), abs(p.y - riquadro.midY) / max(60, riquadro.height / 2 - 50))
            }.max() ?? 1
            #if DEBUG
            registro += String(format: "%.2f a %.0f km, riquadro %.0fx%.0f%@; ", fuori, d / 1000, riquadro.width, riquadro.height, posizione.positionedByUser ? ", utente" : "")
            #endif
            guard !posizione.positionedByUser, scelto == nil else { return }
            guard fuori > 1.01 || (vicini.count > 1 && fuori < 0.7) else { ferma += 1; if ferma == 2 { return }; continue }
            ferma = 0
            d = min(30_000_000, max(4_000, d * fuori / 0.92))
            posizione = .camera(MapCamera(centerCoordinate: z.center, distance: d))
        }
    }

    private func cartina(_ m: MapProxy) -> some View {
        Map(position: $posizione) {
            ForEach(luoghi) { l in
                Annotation("", coordinate: CLLocationCoordinate2D(latitude: l.latitudine, longitude: l.longitudine)) {
                    Button { Vibra.soglia(); withAnimation(.quieta) { scelto = l } } label: {
                        VStack(spacing: 3) {
                            Foto(id: l.copertina).frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 12, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white, lineWidth: scelto?.id == l.id ? 4 : 2) }.shadow(color: .black.opacity(0.25), radius: 5, y: 2)
                            Text(Formati.numero(l.voci.count)).font(.caption.weight(.bold)).padding(.horizontal, 6).background(.background, in: .capsule)
                        }
                    }.buttonStyle(.plain).accessibilityLabel("\(l.voci.count) foto").accessibilityIdentifier("luogo")
                }
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { riquadro = $0 }
        .onMapCameraChange(frequency: .onEnd) { c in
            let g = max(0.0004, c.region.span.longitudeDelta / 6)
            if abs(g / gradi - 1) > 0.15 { gradi = g }
        }
        .task(id: "\(libreria.edizione)-\(gradi)") {
            let v = libreria.voci, a = libreria.archivio.analisi, g = gradi
            let n = await Task.detached(priority: .userInitiated) { Luoghi.raggruppa(v, gradi: g, analisi: a) }.value
            if !Task.isCancelled, !inquadrata, !n.isEmpty {
                inquadrata = true
                // I gruppi appena calcolati seguono lo zoom iniziale, che è il mondo intero: i loro centri cadono fra una città e l'altra e la vista verrebbe sbagliata.
                let veri = await Task.detached(priority: .userInitiated) { Luoghi.raggruppa(v, gradi: 0.5, analisi: a) }.value
                Task { await inquadra(veri, m) }
            }
            if !Task.isCancelled { withAnimation(.quieta) { luoghi = Array(n.prefix(120)); if let s = scelto, !n.contains(where: { $0.id == s.id }) { scelto = nil } } }
        }
        .safeAreaInset(edge: .bottom) {
            if let l = scelto {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) { Text(nome ?? "Luogo").font(.headline); Text(Formati.elementi(foto: libreria.conta(l.voci).foto, video: libreria.conta(l.voci).video)).font(.subheadline).foregroundStyle(.secondary) }
                        Spacer()
                        Button("Scorri") { guida.mazzo = Mazzo(.scelte(nome ?? "Luogo", l.voci), libreria) }.buttonStyle(.glassProminent).accessibilityIdentifier("luogo-scorri")
                        Button("Chiudi", systemImage: "xmark") { withAnimation(.quieta) { scelto = nil } }.labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle).tint(.primary)
                    }.padding(.horizontal, 18)
                    ScrollView(.horizontal) { LazyHStack(spacing: 6) { ForEach(l.voci.prefix(60), id: \.self) { Foto(id: $0).frame(width: 84, height: 84).clipShape(.rect(cornerRadius: Misure.angoloPiccolo, style: .continuous)) } } }.scrollIndicators(.hidden).contentMargins(.horizontal, 16, for: .scrollContent).frame(height: 84)
                }
                .padding(.vertical, 16).glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous)).clipShape(.rect(cornerRadius: 28, style: .continuous)).padding(.horizontal, 10).padding(.bottom, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: l.id) { nome = nil; nome = await Posti.nome(CLLocation(latitude: l.latitudine, longitude: l.longitudine)) }
            }
        }
        #if DEBUG
        .overlay(alignment: .topLeading) { Color.clear.frame(width: 2, height: 2).accessibilityElement().accessibilityLabel(registro).accessibilityIdentifier("mappa-registro") }
        #endif
        .navigationTitle("Mappa").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
}
