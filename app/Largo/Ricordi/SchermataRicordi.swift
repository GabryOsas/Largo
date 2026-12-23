import MapKit
import SwiftUI
import Nucleo

struct SchermataRicordi: View {
    private enum Aperta: Identifiable { case film(Mese), anno(Int); var id: String { switch self { case let .film(m): m.id; case let .anno(a): "\(a)" } } }
    @Environment(Libreria.self) private var libreria
    @State private var aperta: Aperta?

    /// Mesi con abbastanza materiale per un film.
    private var mesi: [Fascia] { libreria.fasce.filter { $0.voci.count >= 6 } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Misure.fessura) {
                    if let f = mesi.first {
                        Button { aperta = .film(f.mese) } label: {
                            Striscia(copertina: f.copertina, altezza: 300) {
                                HStack(alignment: .lastTextBaseline) {
                                    VStack(alignment: .leading, spacing: 1) { Text("Il film di \(Formati.mese(f.mese.mese).minuscola)").font(.largo(.title, .heavy)); Text("I momenti migliori, montati a tempo di musica").font(.subheadline) }
                                    Spacer(minLength: 8); Image(systemName: "play.fill").font(.title2)
                                }
                            }
                        }.buttonStyle(Premuta()).accessibilityIdentifier("film-ultimo")
                        if mesi.count > 1 {
                            ScrollView(.horizontal) {
                                LazyHStack(spacing: Misure.fessura) {
                                    ForEach(mesi.dropFirst()) { f in
                                        Button { aperta = .film(f.mese) } label: {
                                            Foto(id: f.copertina).frame(width: 118, height: 150).overlay { Velo(forza: 0.6) }
                                                .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 0) { Text(Formati.mese(f.mese.mese)).font(.subheadline.weight(.semibold)); Text(String(f.mese.anno)).font(.caption) }.sopraFoto().lineLimit(1).padding(10) }
                                                .contentShape(.rect).accessibilityElement(children: .combine)
                                        }.buttonStyle(Premuta())
                                    }
                                }
                            }.scrollIndicators(.hidden).frame(height: 150)
                        }
                    }
                    if libreria.voci.contains(where: { $0.latitudine != nil }) {
                        NavigationLink { SchermataMappa() } label: {
                            // Il titolo sta fuori: sulla cartina copriva i nomi delle città e le foto.
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .firstTextBaseline) { Text("Mappa").font(.largo(.title2, .heavy)); Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }.padding(.horizontal, Misure.margine)
                                FondoMappa().frame(height: 200).allowsHitTesting(false).accessibilityHidden(true)
                            }.contentShape(.rect).accessibilityElement(children: .combine)
                        }.buttonStyle(Premuta()).padding(.top, 26).accessibilityIdentifier("mappa")
                    }
                    let anni = Dictionary(grouping: libreria.fasce, by: \.mese.anno)
                    ForEach(anni.keys.sorted(by: >), id: \.self) { a in
                        let f = anni[a] ?? [], n = f.reduce(0) { $0 + $1.voci.count }
                        Button { aperta = .anno(a) } label: {
                            Striscia(copertina: f.max { $0.voci.count < $1.voci.count }?.copertina, altezza: 116) {
                                HStack(alignment: .lastTextBaseline) { Text("Il tuo \(String(a))").font(.largo(.title2, .heavy)); Spacer(); Text("\(Formati.numero(n)) foto").font(.subheadline) }
                            }
                        }.buttonStyle(Premuta()).padding(.top, a == anni.keys.max() ? 26 : 0).accessibilityIdentifier("anno-\(a)")
                    }
                    if libreria.pronta, libreria.fasce.isEmpty { ContentUnavailableView("Ancora nessun ricordo", systemImage: "photo.stack", description: Text("Film, mappa e riepiloghi nascono dalle tue foto.")).padding(.top, 100) }
                }.padding(.top, 8).padding(.bottom, 24)
            }
            .navigationTitle("Ricordi").toolbarTitleDisplayMode(.inlineLarge)
        }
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
    static func tutti(_ l: [Luogo]) -> MapCameraPosition { zona(l).map { .region($0) } ?? .automatic }

    static func zona(_ l: [Luogo]) -> MKCoordinateRegion? {
        guard let casa = l.max(by: { ($0.voci.count, $0.id) < ($1.voci.count, $1.id) }) else { return nil }
        func zona(_ x: [Luogo]) -> MKCoordinateRegion {
            let la = x.map(\.latitudine), lo = x.map(\.longitudine)
            let (a, b, c, d) = (la.min()!, la.max()!, lo.min()!, lo.max()!)
            return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (a + b) / 2, longitude: (c + d) / 2), span: MKCoordinateSpan(latitudeDelta: max(0.05, (b - a) * 1.6), longitudeDelta: max(0.05, (d - c) * 1.6)))
        }
        let intera = zona(l)
        if intera.span.longitudeDelta < 70, intera.span.latitudeDelta < 80 { return intera }
        return zona(l.filter { abs($0.longitudine - casa.longitudine) < 20 && abs($0.latitudine - casa.latitudine) < 15 })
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
    /// La zona chiesta all'apertura. Su uno schermo alto MapKit ne mostra meno di quella richiesta e taglia le foto ai lati: si allarga finché ci sta.
    @State private var mira: MKCoordinateRegion?
    @State private var tentativi = 0
    @State private var larghezza = 1.0

    var body: some View {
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
        .onMapCameraChange(frequency: .onEnd) { c in
            let g = max(0.0004, c.region.span.longitudeDelta / 6)
            if abs(g / gradi - 1) > 0.15 { gradi = g }
            guard let m = mira else { return }
            let manca = max(m.span.longitudeDelta / max(c.region.span.longitudeDelta, 0.0001), m.span.latitudeDelta / max(c.region.span.latitudeDelta, 0.0001))
            guard manca > 1.05, tentativi < 3, !posizione.positionedByUser else { mira = nil; return }
            tentativi += 1; larghezza *= manca * 1.02
            let k = larghezza
            posizione = .region(MKCoordinateRegion(center: m.center, span: MKCoordinateSpan(latitudeDelta: min(120, m.span.latitudeDelta * k), longitudeDelta: min(250, m.span.longitudeDelta * k))))
        }
        .task(id: "\(libreria.edizione)-\(gradi)") {
            let v = libreria.voci, a = libreria.archivio.analisi, g = gradi
            let n = await Task.detached(priority: .userInitiated) { Luoghi.raggruppa(v, gradi: g, analisi: a) }.value
            if !Task.isCancelled, !inquadrata, !n.isEmpty { inquadrata = true; mira = Inquadratura.zona(n); posizione = Inquadratura.tutti(n) }
            if !Task.isCancelled { withAnimation(.quieta) { luoghi = Array(n.prefix(120)); if let s = scelto, !n.contains(where: { $0.id == s.id }) { scelto = nil } } }
        }
        .safeAreaInset(edge: .bottom) {
            if let l = scelto {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) { Text(nome ?? "Luogo").font(.headline); Text(Formati.elementi(foto: libreria.conta(l.voci).foto, video: libreria.conta(l.voci).video)).font(.subheadline).foregroundStyle(.secondary) }
                        Spacer()
                        Button("Scorri") { guida.mazzo = Mazzo(.luogo(nome ?? "Luogo", l.voci), libreria) }.buttonStyle(.glassProminent).foregroundStyle(Color(.systemBackground)).accessibilityIdentifier("luogo-scorri")
                        Button("Chiudi", systemImage: "xmark") { withAnimation(.quieta) { scelto = nil } }.labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
                    }.padding(.horizontal, 18)
                    ScrollView(.horizontal) { LazyHStack(spacing: Misure.fessura) { ForEach(l.voci.prefix(60), id: \.self) { Foto(id: $0).frame(width: 84, height: 84) } } }.scrollIndicators(.hidden).frame(height: 84)
                }
                .padding(.vertical, 16).glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous)).clipShape(.rect(cornerRadius: 28, style: .continuous)).padding(.horizontal, 10).padding(.bottom, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: l.id) { nome = nil; nome = await Posti.nome(CLLocation(latitude: l.latitudine, longitude: l.longitudine)) }
            }
        }
        .navigationTitle("Mappa").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
}
