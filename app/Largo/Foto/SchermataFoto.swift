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

    var body: some View {
        @Bindable var guida = guida
        NavigationStack(path: $percorso) {
            Group {
                if libreria.pronta, libreria.tutte.isEmpty {
                    Libero("Vuoto", libreria.permesso == .limitato ? "Scegli quali foto mostrare a Largo in Impostazioni." : "Le foto che scatti appariranno qui.").frame(maxHeight: .infinity, alignment: .top)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            oggi
                            veloci
                            if libreria.permesso == .limitato { Limitato() }
                            if !libreria.album.isEmpty { album }
                            mesi
                        }.padding(.bottom, Misure.sottoLeSchede)
                    }
                    .scrollIndicators(.hidden).accessibilityIdentifier("casa")
                }
            }
            .pagina(sinistra: data, destra: { Comando("", simbolo: "gearshape") { guida.impostazioni = true }.accessibilityLabel("Impostazioni").accessibilityIdentifier("impostazioni") })
            .navigationDestination(for: Tutti.self) { _ in TuttiGliAlbum(spazio: spazio) { percorso.removeLast() } }
        }
        .onChange(of: percorso.isEmpty) { _, vuoto in guida.dentro = !vuoto }
    }

    private struct Tutti: Hashable {}

    private func apri(_ o: Mazzo.Origine) { guida.mazzo = Mazzo(o, libreria) }

    // MARK: Per cominciare

    private var data: String { Date().giornoMese + (libreria.serieAttuale > 1 ? ", \(libreria.serieAttuale) giorni di fila" : "") }

    /// La prima cosa che si vede: le foto scattate in questo giorno negli anni passati.
    private var oggi: some View {
        let quante = libreria.giorno.reduce(0) { $0 + $1.voci.count }, anni = libreria.giorno.map(\.anno)
        let copertina = Raccolte.copertina(libreria.giorno.flatMap(\.voci), libreria.archivio.analisi) ?? libreria.fasce.first?.copertina
        let sotto = quante == 0 ? "In questo giorno non hai foto degli anni passati." : libreria.giornoFatto ? "Fatto. Ci rivediamo domani." : "\(Formati.numero(quante)) foto scattate in questo giorno, " + (anni.count == 1 ? "nel \(anni[0])." : "dal \(anni.last!) al \(anni[0]).")
        let larga = Misure.riga * 2, libera = Misure.larghezza - larga - Misure.margine - 14
        return Button { guida.mazzo = Mazzo(quante > 0 ? .giorno : .caso, libreria) } label: {
            VStack(alignment: .leading, spacing: 14) {
                Nome("Oggi", alta: Misure.cifra, entro: libera)
                Text(sotto).font(.subheadline.weight(.medium)).foregroundStyle(Color.inchiostro).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: libera, alignment: .leading).padding(.leading, Misure.margine).padding(.vertical, 12)
            .frame(width: Misure.larghezza, alignment: .leading).frame(minHeight: 176, alignment: .top)
            .background(alignment: .trailing) { if let copertina { Foto(id: copertina).frame(width: larga).matchedTransitionSource(id: quante > 0 ? "giorno" : "caso-eroe", in: spazio) { $0.clipShape(.rect(cornerRadius: 0)) } } }
            .clipped().contentShape(.rect).accessibilityElement(children: .ignore).accessibilityLabel("In questo giorno, \(sotto)").accessibilityAddTraits(.isButton)
        }.buttonStyle(Premuta()).disabled(libreria.voci.isEmpty).accessibilityIdentifier("giorno")
    }

    @ViewBuilder private var veloci: some View {
        let r = libreria.recenti
        Button { apri(.recenti) } label: { RigaFoto(parola: "Recenti", sotto: r.isEmpty ? "Tutto visto" : "\(Formati.numero(r.count)) da vedere", foto: Array(r.prefix(2)), sorgente: ("recenti", spazio)) }
            .buttonStyle(Premuta()).accessibilityIdentifier("recenti")
        Button { apri(.caso) } label: { RigaFoto(parola: "A caso", sotto: "30 per volta", foto: casuali, sorgente: ("caso", spazio)) }
            .buttonStyle(Premuta()).accessibilityIdentifier("caso")
        if !libreria.dopo.isEmpty {
            Button { apri(.dopo) } label: { RigaFoto(parola: "Da decidere", sotto: "\(Formati.numero(libreria.dopo.count)) messe da parte", foto: Array(libreria.dopo.suffix(2).reversed()), sorgente: ("dopo", spazio)) }
                .buttonStyle(Premuta()).accessibilityIdentifier("da-decidere")
        }
    }

    /// Cambiano una volta al giorno, non a ogni ridisegno.
    private var casuali: [String] {
        let buone = libreria.fasce.compactMap(\.copertina)
        guard !buone.isEmpty else { return Array(libreria.voci.prefix(2).map(\.id)) }
        let k = Int(Date().timeIntervalSince1970 / 86_400) &* 7919
        return buone.count < 2 ? buone : [buone[k % buone.count], buone[(k + 1) % buone.count]]
    }

    // MARK: Album

    @ViewBuilder private var album: some View {
        TitoloSezione("Album") {
            if libreria.album.count > 3 { Tasto("Mostra tutti", piccolo: true) { percorso.append(Tutti()) }.accessibilityIdentifier("tutti-album") }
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
        @Bindable var prefs = prefs
        return Menu {
            Picker("Ordina i mesi", selection: $prefs.ordineMesi.animation(.quieta)) {
                Text("Per data").tag(Preferenze.Ordine.data); Text("Per spazio occupato").tag(Preferenze.Ordine.peso); Text("Per numero di foto").tag(Preferenze.Ordine.numero)
            }.pickerStyle(.inline)
            Picker("Dentro il mese", selection: $prefs.primaLeVecchie) { Text("Dalla più vecchia").tag(true); Text("Dalla più recente").tag(false) }.pickerStyle(.inline)
        } label: { Tasto.Scritta(testo: prefs.ordineMesi == .data ? "Per data" : prefs.ordineMesi == .peso ? "Per spazio" : "Per numero", simbolo: "arrow.up.arrow.down", piccolo: true) }
            .buttonStyle(.plain).accessibilityIdentifier("ordina")
    }

    private func fascia(_ f: Fascia, conAnno: Bool) -> some View {
        let n = f.voci.count, resta = f.voci.lazy.filter { $0 != f.copertina && libreria.scelta($0) == .nessuna }.prefix(1), iniziata = f.decise > 0 && !f.finita
        return Button { if f.finita { daCapo = f } else { apri(.mese(f.mese)) } } label: {
            RigaFoto(parola: Formati.mese(f.mese.mese),
                     sotto: ((conAnno ? "\(String(f.mese.anno)), " : "") + (f.finita ? "finito" : iniziata ? "\(Formati.numero(n - f.decise)) da vedere su \(Formati.numero(n))" : "\(Formati.numero(n)) foto, \(Formati.byte(f.byte))")).iniziale,
                     quota: iniziata ? f.avanzamento : nil, foto: f.finita ? [] : [f.copertina].compactMap { $0 } + resta, sorgente: (f.id, spazio))
        }
        .buttonStyle(Premuta())
        .accessibilityIdentifier("mese-\(f.id)")
        // La domanda nasce dal mese toccato, non dal centro dello schermo.
        .confirmationDialog("\(Formati.mese(f.mese.mese)) \(String(f.mese.anno)) è finito", isPresented: Binding(get: { daCapo?.id == f.id }, set: { if !$0 { daCapo = nil } }), titleVisibility: .visible) {
            let segnate = f.voci.filter { libreria.scelta($0) == .elimina }
            if !segnate.isEmpty { Button("Rivedi \(segnate.count == 1 ? "quella" : "le \(Formati.numero(segnate.count))") da eliminare") { guida.riepilogo = Rivedere(ids: segnate) } }
            Button("Riguarda dall'inizio") { libreria.riapri(f.voci); apri(.mese(f.mese)) }
        } message: { Text("Riguardandolo dall'inizio le scelte fatte su questo mese ripartono da zero. Nessuna foto viene eliminata.") }
    }
}

// MARK: Pezzi

private struct RigaAlbum: View {
    var album: Album
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    var body: some View {
        Button { guida.mazzo = Mazzo(.album(album.id, album.titolo), libreria) } label: { RigaFoto(parola: album.titolo, sotto: "\(Formati.numero(album.quante)) foto", foto: [album.copertina].compactMap { $0 }, sorgente: (album.id, spazio)) }.buttonStyle(Premuta())
    }
}

private struct Limitato: View {
    @Environment(\.openURL) private var apri
    var body: some View {
        HStack(spacing: 12) {
            Text("Largo vede solo le foto che hai scelto.").font(.subheadline.weight(.medium))
            Spacer(minLength: 0)
            Tasto("Mostra tutte", piccolo: true) { if let u = URL(string: UIApplication.openSettingsURLString) { apri(u) } }
        }.padding(.horizontal, Misure.margine).padding(.top, 8)
    }
}

private struct TuttiGliAlbum: View {
    var spazio: Namespace.ID
    var torna: () -> Void
    @Environment(Libreria.self) private var libreria

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                let miei = libreria.album.filter { !$0.sistema }, tipi = libreria.album.filter(\.sistema)
                if !miei.isEmpty { TitoloSezione("I tuoi album"); ForEach(miei) { RigaAlbum(album: $0, spazio: spazio) } }
                if !tipi.isEmpty { TitoloSezione("Per tipo"); ForEach(tipi) { RigaAlbum(album: $0, spazio: spazio) } }
            }.padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .pagina("Album", indietro: "Foto", torna: torna)
    }
}
