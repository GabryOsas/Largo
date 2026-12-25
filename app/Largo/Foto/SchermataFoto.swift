import SwiftUI
import Nucleo

/// La casa: le foto di oggi, i modi veloci per cominciare, gli album e tutti i mesi.
struct SchermataFoto: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(Preferenze.self) private var prefs
    @State private var daCapo: Fascia?
    @State private var percorso = NavigationPath()
    @State private var ordinando = false

    var body: some View {
        @Bindable var guida = guida
        NavigationStack(path: $percorso) {
            Group {
                if libreria.pronta, libreria.tutte.isEmpty {
                    Libero("Nessuna foto", libreria.permesso == .limitato ? "Scegli quali foto mostrare a Largo in Impostazioni." : "Le foto che scatti appariranno qui.").frame(maxHeight: .infinity, alignment: .top)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            oggi
                            // Finché non si sa che foto ci sono non si dice niente: "le hai viste tutte" sarebbe falso.
                            if libreria.pronta {
                                veloci
                                if libreria.permesso == .limitato { Limitato() }
                                if !libreria.album.isEmpty { album }
                                mesi
                            }
                        }.padding(.bottom, Misure.sottoLeSchede)
                    }
                    .scrollIndicators(.hidden).accessibilityIdentifier("casa")
                }
            }
            .pagina(sinistra: data, destra: { Comando("Impostazioni") { guida.impostazioni = true }.accessibilityIdentifier("impostazioni") })
            .navigationDestination(for: Tutti.self) { _ in TuttiGliAlbum(spazio: spazio) { percorso.removeLast() } }
        }
        .onChange(of: percorso.isEmpty) { _, vuoto in guida.dentro = !vuoto }
        .opzioni(aperte: $ordinando, [
            Opzioni("Ordina i mesi", [ordine(.data, "Per data"), ordine(.peso, "Per spazio occupato"), ordine(.numero, "Per numero di foto")]),
            Opzioni("Dentro il mese", [true, false].map { v in Opzione(v ? "Dalla più vecchia" : "Dalla più recente", scelta: prefs.primaLeVecchie == v) { prefs.primaLeVecchie = v } }),
        ])
    }

    private func ordine(_ o: Preferenze.Ordine, _ t: String) -> Opzione { Opzione(t, scelta: prefs.ordineMesi == o) { withAnimation(.quieta) { prefs.ordineMesi = o } } }

    private struct Tutti: Hashable {}

    private func apri(_ o: Mazzo.Origine) { guida.mazzo = Mazzo(o, libreria) }

    // MARK: Per cominciare

    private var data: String { Date().giornoMese + (libreria.serieAttuale > 1 ? ", \(libreria.serieAttuale) giorni di fila" : "") }

    /// La prima cosa che si vede: le foto scattate in questo giorno negli anni passati, e il comando per scorrerle.
    @ViewBuilder private var oggi: some View {
        let voci = libreria.giorno.flatMap(\.voci), anni = libreria.giorno.map(\.anno), fatto = libreria.giornoFatto
        let sotto = !libreria.pronta ? " " : voci.isEmpty ? "Negli anni passati, in questo giorno, niente foto." : fatto ? "Le hai viste tutte. Domani ce ne sono altre." : "\(Formati.numero(voci.count)) foto di questo giorno, " + (anni.count == 1 ? "nel \(anni[0])" : "dal \(anni.last!) al \(anni[0])")
        Titolo("Oggi", sotto, detto: "In questo giorno. \(sotto)")
        if libreria.pronta, !voci.isEmpty, !fatto {
            Striscione(foto: vetrina(voci)) { apri(.giorno) }.matchedTransitionSource(id: "giorno", in: spazio)
            Banda(voci.count == 1 ? "Guardala" : "Guardale", detto: "Guarda le foto di oggi, \(sotto)") { apri(.giorno) }.padding(.top, Misure.filo).padding(.bottom, 8).accessibilityIdentifier("giorno")
        }
    }

    /// Le foto di oggi, la più bella per prima, poi una per anno. Due scatti dello stesso momento non stanno mai vicini: sembrerebbero la stessa foto.
    private func vetrina(_ v: [Voce]) -> [String] {
        let gruppi = (libreria.inventario.simili + libreria.inventario.copie).map(\.voci), prima = Raccolte.copertina(v, libreria.archivio.analisi)
        let anni = libreria.giorno.compactMap { g in g.voci.first { $0.id != prima && !$0.video }?.id }
        var x: [String] = [], escluse = Set<String>()
        for id in [prima].compactMap({ $0 }) + anni + v.map(\.id) where x.count < 8 && !escluse.contains(id) {
            x.append(id); escluse.insert(id)
            for g in gruppi where g.contains(id) { escluse.formUnion(g) }
        }
        return x
    }

    @ViewBuilder private var veloci: some View {
        let r = libreria.recenti
        Button { apri(.recenti) } label: { RigaFoto(parola: "Recenti", sotto: r.isEmpty ? "Le hai viste tutte" : "\(Formati.numero(r.count)) da vedere", foto: r.first, sorgente: ("recenti", spazio)) }
            .buttonStyle(Premuta()).disabled(r.isEmpty).accessibilityIdentifier("recenti")
        Button { apri(.caso) } label: { RigaFoto(parola: "A caso", sotto: "30 foto per volta", foto: casuale, sorgente: ("caso", spazio)) }
            .buttonStyle(Premuta()).accessibilityIdentifier("caso")
        if !libreria.dopo.isEmpty {
            Button { apri(.dopo) } label: { RigaFoto(parola: "Da decidere", sotto: "\(Formati.quanti(libreria.dopo.count, "messa", "messe")) da parte", foto: libreria.dopo.last, sorgente: ("dopo", spazio)) }
                .buttonStyle(Premuta()).accessibilityIdentifier("da-decidere")
        }
    }

    /// Cambia una volta al giorno, non a ogni ridisegno.
    private var casuale: String? {
        let buone = libreria.fasce.compactMap(\.copertina)
        return buone.isEmpty ? libreria.voci.first?.id : buone[Int(Date().timeIntervalSince1970 / 86_400) &* 7919 % buone.count]
    }

    // MARK: Album

    @ViewBuilder private var album: some View {
        TitoloSezione("Album") {
            if libreria.album.count > 3 { Tasto("Mostra tutti") { percorso.append(Tutti()) }.accessibilityIdentifier("tutti-album") }
        }
        ForEach(libreria.album.prefix(3)) { RigaAlbum(album: $0, spazio: spazio) }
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
        if prefs.ordineMesi == .data {
            let anni = Dictionary(grouping: ordinate, by: \.mese.anno), ultimo = anni.keys.max()
            ForEach(anni.keys.sorted(by: >), id: \.self) { a in
                TitoloSezione(String(a)) { if a == ultimo { ordina } }
                ForEach(anni[a] ?? []) { fascia($0, conAnno: false) }
            }
        } else {
            TitoloSezione("Mesi") { ordina }
            ForEach(ordinate) { fascia($0, conAnno: true) }
        }
    }

    private var ordina: some View {
        Tasto(prefs.ordineMesi == .data ? "Per data" : prefs.ordineMesi == .peso ? "Per spazio" : "Per numero") { ordinando = true }.accessibilityHint("Cambia l'ordine dei mesi").accessibilityIdentifier("ordina")
    }

    /// Quanto pesa si scrive solo quando si sa: una stima cambierebbe da sola sotto gli occhi.
    private func fascia(_ f: Fascia, conAnno: Bool) -> some View {
        let n = f.voci.count, iniziata = f.decise > 0 && !f.finita
        return Button { if f.finita { daCapo = f } else { apri(.mese(f.mese)) } } label: {
            RigaFoto(parola: Formati.mese(f.mese.mese) + (conAnno ? " \(f.mese.anno)" : ""), sotto: f.finita ? "Finito, \(Formati.numero(n)) foto" : iniziata ? "Restano \(Formati.numero(n - f.decise)) di \(Formati.numero(n))" : "\(Formati.numero(n)) foto",
                     valore: f.finita || !f.pesoEsatto ? nil : Formati.byte(f.byte), foto: f.finita ? nil : f.copertina, sorgente: (f.id, spazio))
        }
        .buttonStyle(Premuta())
        .accessibilityIdentifier("mese-\(f.id)")
        .modifier(MeseFinito(f: f, aperta: Binding(get: { daCapo?.id == f.id }, set: { if !$0 { daCapo = nil } })) { apri(.mese(f.mese)) })
    }
}

// MARK: Pezzi

/// Un mese già finito si può rivedere o ricominciare.
private struct MeseFinito: ViewModifier {
    var f: Fascia
    @Binding var aperta: Bool
    var ricomincia: () -> Void
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    func body(content: Content) -> some View {
        let segnate = aperta ? f.voci.filter { libreria.scelta($0) == .elimina } : []
        content.domanda("\(Formati.mese(f.mese.mese)) \(String(f.mese.anno)) è finito", "Riguardandolo dall'inizio le scelte fatte su questo mese ripartono da zero. Nessuna foto viene eliminata.", aperta: $aperta,
            segnate.isEmpty ? nil : Lastra("Rivedi \(Formati.numero(segnate.count))", sotto: "da eliminare", .rossa) { guida.riepilogo = Rivedere(ids: segnate) },
            Lastra("Riguarda", sotto: "dall'inizio", detto: "Riguarda dall'inizio") { libreria.riapri(f.voci); ricomincia() })
    }
}

/// Le foto in fila, ognuna con la sua forma, che escono dal bordo dello schermo. Se sono poche si allargano fino a riempire la riga.
private struct Striscione: View {
    var foto: [String]
    var azione: () -> Void
    @Environment(Libreria.self) private var libreria
    private static let alta: CGFloat = 150

    var body: some View {
        let larghe = foto.map { id -> CGFloat in let r = CartaVista.forma(id, libreria); return (Self.alta * min(1.34, max(0.72, r))).rounded() }
        let tutte = larghe.reduce(0, +) + Misure.filo * CGFloat(max(0, foto.count - 1)), k = tutte < Misure.piena ? (Misure.piena - Misure.filo * CGFloat(max(0, foto.count - 1))) / max(1, larghe.reduce(0, +)) : 1
        ScrollView(.horizontal) {
            HStack(spacing: Misure.filo) {
                ForEach(Array(foto.enumerated()), id: \.element) { i, id in
                    Button(action: azione) { Foto(id: id).frame(width: larghe[i] * k, height: Self.alta).clipShape(.rect(cornerRadius: Misure.angolo)).contentShape(.rect) }.buttonStyle(Premuta())
                }
            }
        }
        // Per VoiceOver basta il comando sotto.
        .scrollIndicators(.hidden).contentMargins(.horizontal, Misure.margine, for: .scrollContent).scrollBounceBehavior(.basedOnSize, axes: .horizontal).accessibilityHidden(true)
    }
}

private struct RigaAlbum: View {
    var album: Album
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    var body: some View {
        Button { guida.mazzo = Mazzo(.album(album.id, album.titolo), libreria) } label: { RigaFoto(parola: album.titolo, sotto: "\(Formati.numero(album.quante)) foto", foto: album.copertina, sorgente: (album.id, spazio)) }.buttonStyle(Premuta())
    }
}

private struct Limitato: View {
    @Environment(\.openURL) private var apri
    var body: some View {
        HStack(spacing: 12) {
            Text("Largo vede solo le foto che hai scelto.").font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
            Tasto("Mostra tutte") { if let u = URL(string: UIApplication.openSettingsURLString) { apri(u) } }
        }.padding(.horizontal, Misure.margine).padding(.top, 12)
    }
}

private struct TuttiGliAlbum: View {
    var spazio: Namespace.ID
    var torna: () -> Void
    @Environment(Libreria.self) private var libreria

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Titolo("Album")
                let miei = libreria.album.filter { !$0.sistema }, tipi = libreria.album.filter(\.sistema)
                if !miei.isEmpty { TitoloSezione("I tuoi album"); ForEach(miei) { RigaAlbum(album: $0, spazio: spazio) } }
                if !tipi.isEmpty { TitoloSezione("Per tipo"); ForEach(tipi) { RigaAlbum(album: $0, spazio: spazio) } }
            }.padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .pagina("Album", dopo: true, indietro: "Foto", torna: torna)
    }
}
