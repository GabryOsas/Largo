import MapKit
import SwiftUI
import Nucleo

/// Cerca con parole proprie fra argomenti, testo, date, luoghi e peso. Senza scrivere niente si sfoglia per argomento.
struct SchermataCerca: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.dynamicTypeSize) private var corpo
    @State private var testo = ""
    @State private var trovate: [String]?
    /// Parole trovate dal modello di Apple quando quelle scritte non bastano.
    @State private var forse: [String] = []

    private static let esempi = ["Video pesanti", "Screenshot del mese scorso", "Tramonti", "Selfie dell'anno scorso"]

    var body: some View {
        NavigationStack {
            Group {
                if testo.trimmingCharacters(in: .whitespaces).isEmpty { sfoglia } else if let trovate {
                    let via = Set(libreria.cestino), vive = trovate.filter { libreria.voce($0) != nil && !via.contains($0) }
                    if vive.isEmpty { ContentUnavailableView("Nessun risultato", systemImage: "magnifyingglass", description: Text(attesa ?? "Prova con una parola più semplice, un mese o un luogo.")) } else {
                        GrigliaScelta(sezioni: [Sezione(voci: vive)]) { testa(vive) }
                    }
                } else { Color.clear }
            }
            .navigationTitle("Cerca").toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(for: Vocabolario.Argomento.self) { a in
                let v = (libreria.argomenti.first { $0.argomento == a }?.voci ?? []).filter { libreria.voce($0) != nil }
                GrigliaScelta(sezioni: libreria.perMese(v), mazzo: .scelte(a.nome, v)) { EmptyView() }
                    .navigationTitle(a.nome).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
            }
        }
        .searchable(text: $testo, prompt: "Mare, scontrini, agosto 2025")
        .task(id: testo) { await cerca() }
        .onChange(of: libreria.edizione) { Task { await cerca() } }
    }

    /// Finché le foto non sono state guardate tutte, un risultato vuoto può dipendere da quello.
    private var attesa: String? { libreria.scansione.attiva ? "Largo sta ancora guardando le foto: fra poco troverà di più." : nil }

    private func testa(_ v: [String]) -> some View {
        let n = libreria.conta(v), p = libreria.peso(v)
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(Formati.elementi(foto: n.foto, video: n.video)), \(Formati.byte(p.byte))").font(.headline)
                if !forse.isEmpty { Text("Per \(forse.joined(separator: ", "))").font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            Button("Scorri") { guida.mazzo = Mazzo(.scelte(testo, v), libreria) }.accessibilityIdentifier("cerca-scorri")
        }.padding(.horizontal, Misure.margine).padding(.top, 6).padding(.bottom, 12)
    }

    // MARK: Sfogliare

    private var sfoglia: some View {
        let copertine = copertine
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if !libreria.argomenti.isEmpty {
                    TitoloSezione("Argomenti")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Misure.spazio, alignment: .top), count: corpo.isAccessibilitySize ? 1 : 2), spacing: 20) {
                        ForEach(libreria.argomenti, id: \.argomento) { a in
                            NavigationLink(value: a.argomento) { Tessera(copertina: copertine[a.argomento.nome], nome: a.argomento.nome, sotto: Formati.numero(a.voci.count)) }
                                .buttonStyle(Premuta()).accessibilityIdentifier("argomento-\(a.argomento.nome)")
                        }
                    }.padding(.horizontal, Misure.margine)
                }
                TitoloSezione("Prova a scrivere").padding(.top, libreria.argomenti.isEmpty ? 0 : 18)
                VStack(spacing: 0) {
                    ForEach(Self.esempi, id: \.self) { e in
                        Button { testo = e } label: {
                            HStack(spacing: 12) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); Text(e); Spacer(minLength: 0) }.padding(.vertical, 13).contentShape(.rect)
                        }.buttonStyle(.plain)
                        if e != Self.esempi.last { Divider().padding(.leading, 34) }
                    }
                }.padding(.horizontal, Misure.margine)
            }.padding(.top, 8).padding(.bottom, 24)
        }
    }

    /// La foto migliore di ogni argomento, senza mostrare due volte la stessa.
    private var copertine: [String: String] {
        var usate = Set<String>()
        return libreria.argomenti.reduce(into: [:]) { r, a in
            let v = a.voci.prefix(80).compactMap { libreria.voce($0) }
            guard let c = Raccolte.copertina(v.filter { !usate.contains($0.id) }, libreria.archivio.analisi) ?? v.first?.id else { return }
            usate.insert(c); r[a.argomento.nome] = c
        }
    }

    // MARK: Trovare

    private func cerca() async {
        let q = testo.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { trovate = nil; forse = []; return }
        try? await Task.sleep(for: .milliseconds(180))
        guard !Task.isCancelled else { return }
        let d = Domanda.capisci(q, oggi: Date(), calendario: libreria.calendario)
        var r = await libreria.cerca(d)
        guard !Task.isCancelled else { return }
        forse = []
        if !r.isEmpty { trovate = r }
        // Le parole che non sono argomenti possono essere luoghi: si chiede alle mappe quando chi scrive si ferma.
        let ignote = Ricerca.sconosciute(d)
        if !ignote.isEmpty, libreria.voci.contains(where: { $0.latitudine != nil }) {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            var vicine: [String: @Sendable (Voce) -> Bool] = [:]
            for p in ignote.prefix(3) { if let z = await Zone.cerca(p) { vicine[p] = z.contiene } }
            guard !Task.isCancelled else { return }
            if !vicine.isEmpty { r = await libreria.cerca(d, vicine: vicine); guard !Task.isCancelled else { return }; if !r.isEmpty { trovate = r } }
        }
        guard r.isEmpty else { return }
        trovate = []
        let idee = await Interprete.idee(per: q)
        guard !Task.isCancelled, !idee.isEmpty else { return }
        var visti = Set<String>(), insieme: [String] = []
        for i in idee {
            var x = d; x.parole = [Testo.liscio(i)]
            for id in await libreria.cerca(x) where visti.insert(id).inserted { insieme.append(id) }
        }
        guard !Task.isCancelled, !insieme.isEmpty else { return }
        forse = idee; trovate = insieme
    }
}

/// La zona di un luogo scritto a parole, secondo le mappe di Apple.
struct Zona: Sendable {
    var latitudine: Double, longitudine: Double, alto: Double, largo: Double
    @Sendable func contiene(_ v: Voce) -> Bool {
        guard let la = v.latitudine, let lo = v.longitudine else { return false }
        return abs(la - latitudine) <= alto && abs(lo - longitudine) <= largo
    }
}

@MainActor enum Zone {
    private static var note: [String: Zona] = [:]
    private static var vuote = Set<String>()

    static func cerca(_ p: String) async -> Zona? {
        guard p.count >= 3, !vuote.contains(p) else { return nil }
        if let z = note[p] { return z }
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = p; r.resultTypes = .address
        r.addressFilter = MKAddressFilter(including: [.locality, .subAdministrativeArea, .administrativeArea, .country])
        do {
            let e = try await MKLocalSearch(request: r).start()
            // Solo se il luogo si chiama davvero così: le mappe propongono sempre qualcosa.
            guard let m = e.mapItems.first(where: { Testo.liscio($0.name ?? "").contains(p) }) else { vuote.insert(p); return nil }
            let s = e.boundingRegion.span, c = m.location.coordinate
            let z = Zona(latitudine: c.latitude, longitudine: c.longitude, alto: min(12, max(0.12, s.latitudeDelta / 2)), largo: min(16, max(0.16, s.longitudeDelta / 2)))
            note[p] = z
            return z
        } catch { return nil }
    }
}
