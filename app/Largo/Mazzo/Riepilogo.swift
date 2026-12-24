import SwiftUI
import Nucleo

/// Il muro delle foto: tre per riga, sotto la cifra.
@MainActor enum Muro {
    static let colonne = 3, lato = Misure.larghezza / 3
    /// Dove comincia, contando dalla testata: la schermata finale lo ritrova allo stesso posto.
    static let sopra: CGFloat = 132
}

/// Tutto quello che sta per essere eliminato, sotto gli occhi, prima che succeda. Togliendo la spunta una foto resta; rimettendola, se ne va con le altre.
struct Riepilogo: View {
    /// Le foto passate in una sessione; senza, tutte quelle segnate.
    var sessione: [String]?
    var titolo = "Da eliminare"
    /// Alla fine di un mazzo si può tornare sull'ultima foto; altrove si torna da dove si è venuti.
    var indietro: (() -> Void)?
    var chiudi: (() -> Void)?
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var lista: [String] = []
    @State private var tutte = false
    /// Mentre iOS elimina il muro resta com'è: le foto non devono sparire prima di uscire di scena.
    @State private var ferme: [String]?
    @State private var guaio: String?
    @State private var esito: Esito?

    private struct Esito { var pulizia: Libreria.Pulizia, muro: [UIImage] }
    private var segnate: [String] { ferme ?? lista.filter { libreria.scelta($0) == .elimina } }

    var body: some View {
        if let esito { Fatto(pulizia: esito.pulizia, muro: esito.muro, chiudi: fine) } else {
            let segnate = segnate
            ScrollView {
                VStack(spacing: 0) {
                    cifra(segnate)
                    LazyVGrid(columns: Misure.colonne(Muro.colonne).map { GridItem(.fixed($0), spacing: 0) }, spacing: 0) {
                        ForEach(lista, id: \.self) { id in
                            let si = ferme != nil || libreria.scelta(id) == .elimina
                            Casella(id: id, segnata: si, sbiadita: !si) { cambia([id], si ? .tieni : .elimina) }
                        }
                    }
                    if altre > 0 { Tasto("Mostra anche le altre \(Formati.numero(altre)) già segnate") { withAnimation(movimento) { tutte = true; lista += libreria.cestino.filter { !lista.contains($0) } } }.padding(Misure.margine) }
                }.padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .fondo { piede(segnate) }
            .modifier(Testa(titolo: titolo, indietro: indietro, fine: fine))
            .onAppear { if lista.isEmpty { lista = sessione?.filter { libreria.scelta($0) == .elimina } ?? libreria.cestino } }
            .alert("Eliminazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        }
    }

    /// A sinistra si torna sempre indietro. Alla fine di un mazzo c'è anche Chiudi, che lascia tutto segnato per un'altra volta.
    private struct Testa: ViewModifier {
        var titolo: String
        var indietro: (() -> Void)?
        var fine: () -> Void
        func body(content: Content) -> some View {
            if let indietro { content.pagina(titolo, indietro: "Ultima foto", id: "riepilogo-indietro", torna: indietro) { Comando("Chiudi", azione: fine).accessibilityIdentifier("riepilogo-chiudi") } }
            else { content.pagina(titolo, indietro: "Indietro", id: "riepilogo-chiudi", torna: fine) }
        }
    }

    private var movimento: Animation? { fermo ? nil : .quieta }
    private var altre: Int { sessione == nil || tutte ? 0 : libreria.cestino.filter { !lista.contains($0) }.count }

    private func fine() { chiudi?() ?? esci() }
    private func cambia(_ ids: [String], _ s: Scelta) { guard ferme == nil else { return }; Vibra.tieni(); withAnimation(movimento) { libreria.correggi(ids, s) } }

    private func cifra(_ segnate: [String]) -> some View {
        let n = libreria.conta(segnate), t = segnate.isEmpty ? "0 MB" : Formati.byte(libreria.peso(segnate).byte)
        // Che fine fanno si legge sempre: nel titolo, oppure qui quando il titolo è un mese o un traguardo.
        let sorte = titolo == "Da eliminare" ? "" : " da eliminare"
        let frase = segnate.isEmpty ? "Restano tutte: non si elimina niente." : "\(Formati.elementi(foto: n.foto, video: n.video))\(sorte). " + (segnate.count > 1 ? "Tocca quelle che vuoi tenere." : n.video == 1 ? "Toccalo per tenerlo." : "Toccala per tenerla.")
        return VStack(alignment: .leading, spacing: 14) {
            Nome(t, alta: Misure.cifra)
            Text(frase).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Misure.margine).padding(.top, 12).padding(.bottom, 14).frame(maxWidth: .infinity, minHeight: Muro.sopra, alignment: .topLeading).accessibilityElement(children: .combine).accessibilityLabel("\(t). \(frase)")
    }

    /// Che fine fanno i doppioni: ne resta sempre uno, oppure lo si dice con il rimedio accanto.
    @ViewBuilder private func avviso(_ segnate: [String]) -> some View {
        let p = libreria.persi(segnate)
        if !p.isEmpty {
            HStack(spacing: 12) {
                Text(p.count == 1 ? (p[0].stessaImmagine ? "Di una foto elimini tutte le copie." : "Di un gruppo di foto simili non ne resta nessuna.") : "Di \(Formati.numero(p.count)) gruppi non resta nessuna foto.").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Tasto(p.count == 1 ? "Tienine una" : "Una per gruppo", piccolo: true) { cambia(p.map(\.migliore), .tieni) }.accessibilityIdentifier("tieni-una")
            }
        } else if libreria.doppioni(fra: segnate) {
            Text("Di ogni gruppo di doppioni resta almeno una foto.").didascalia().accessibilityIdentifier("resta-una")
        }
    }

    @ViewBuilder private func piede(_ segnate: [String]) -> some View {
        let n = libreria.conta(segnate)
        VStack(alignment: .leading, spacing: 6) {
            avviso(segnate)
            if !segnate.isEmpty { Text("Per 30 giorni \(segnate.count == 1 ? "la ritrovi" : "le ritrovi") in Eliminati di recente.").didascalia() }
            // Cambiare idea su tutto è un tocco solo, e si torna indietro con lo stesso tasto.
            if segnate.isEmpty { Tasto("Rimetti tutte da eliminare", simbolo: "arrow.uturn.backward") { cambia(lista, .elimina) }.accessibilityIdentifier("rimetti-tutte") }
            else { Tasto("Non eliminare niente") { cambia(segnate, .tieni) }.disabled(ferme != nil).accessibilityIdentifier("tieni-tutte") }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 10).padding(.bottom, 12).overlay(alignment: .top) { Filo() }
        Lastra(segnate.isEmpty ? "Fine" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video))", ruolo: segnate.isEmpty ? nil : .destructive, lavora: ferme != nil) {
            if segnate.isEmpty { fine() } else { elimina(segnate) }
        }.accessibilityIdentifier("conferma-elimina")
    }

    private func elimina(_ ids: [String]) {
        // Quelle che hai deciso di tenere lasciano la lista: da qui in poi si vede solo quello che se ne va.
        ferme = ids; lista = ids
        Task {
            defer { ferme = nil }
            do {
                let muro = await Fatto.muro(ids, libreria)
                guard let p = try await libreria.elimina(ids) else { return }
                Vibra.riuscito()
                esito = Esito(pulizia: p, muro: muro)
            } catch { guaio = error.localizedDescription }
        }
    }
}

/// Una foto quadrata in una griglia, con il segno di scelta nell'angolo.
struct Casella: View {
    var id: String
    var segnata: Bool
    /// La foto resta in vista ma non fa più parte di quelle da eliminare.
    var sbiadita = false
    /// Rosso solo se scegliere vuol dire eliminare.
    var rosso = true
    var etichetta: String?
    var azione: () -> Void
    @Environment(Libreria.self) private var libreria

    var body: some View {
        let v = libreria.voce(id), t = etichetta ?? (v?.video == true ? Formati.durata(v!.durata) : nil)
        Button(action: azione) {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { Foto(id: id).opacity(sbiadita ? 0.35 : 1) }
                .overlay(alignment: .bottomLeading) { if let t { Targa(t).padding(.trailing, 36) } }
                .overlay(alignment: .bottomTrailing) { Segno(si: segnata, rosso: rosso).padding(6) }
                .clipped().contentShape(.rect)
        }
        .buttonStyle(Premuta())
        .contextMenu { Button(segnata ? "Togli la spunta" : "Seleziona", action: azione) } preview: { Anteprima(id: id).environment(libreria) }
        .accessibilityLabel([v?.video == true ? "Video" : "Foto", v?.data?.giornoCompleto, v?.testoPeso, etichetta].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(segnata ? (rosso ? "Da eliminare" : "Selezionato") : "Non selezionata")
        .accessibilityIdentifier("casella")
    }
}

/// Tenendo premuto: la foto intera, con le sue proporzioni.
struct Anteprima: View {
    var id: String
    @Environment(Libreria.self) private var libreria
    var body: some View {
        let v = libreria.voce(id)
        let r = CGFloat(max(1, v?.larghezza ?? 3)) / CGFloat(max(1, v?.altezza ?? 4))
        Foto(id: id, riempi: false).frame(width: min(360, 560 * r), height: min(360, 560 * r) / r)
    }
}

/// Lo spazio si apre: le foto escono e la cifra si allarga nel posto che hanno lasciato. Poi l'unico passo che iOS lascia a te.
struct Fatto: View {
    var pulizia: Libreria.Pulizia
    /// Le foto appena eliminate, com'erano sullo schermo.
    var muro: [UIImage] = []
    var chiudi: () -> Void
    @Environment(\.openURL) private var apri
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var disco = Disco.noto
    @State private var largo = false
    @State private var visibili = false

    private static let passi = ["In Foto apri Raccolte", "Scorri in fondo a Eliminati di recente", "Tocca Seleziona, i tre puntini, Elimina tutto"]

    /// Le miniature che riempiono lo schermo, prese prima di eliminare.
    static func muro(_ ids: [String], _ l: Libreria) async -> [UIImage] { await Immagini.miniature(ids.prefix(18).compactMap { l.asset[$0] }, lato: Muro.lato * 2) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CifraLarga(testo: Formati.byte(pulizia.byte), larga: largo).padding(.top, 12)
                Text("\(Formati.elementi(foto: pulizia.foto, video: pulizia.video)) in Eliminati di recente").font(.subheadline.weight(.medium)).padding(.top, 14)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Per avere subito lo spazio").font(.title3.weight(.bold)).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
                    ForEach(Array(Self.passi.enumerated()), id: \.offset) { i, p in Passo(numero: i + 1, testo: p) }
                    // Con pochi megabyte le due cifre sarebbero uguali: il confronto si mostra solo quando dice qualcosa.
                    Text((Formati.byte(disco.libero) == Formati.byte(disco.libero + pulizia.byte) ? "" : "Adesso hai \(Formati.byte(disco.libero)) liberi, dopo \(Formati.byte(disco.libero + pulizia.byte)). ") + "Altrimenti iOS lo fa da solo fra 30 giorni.").didascalia().padding(.top, 6)
                }.padding(.top, 44).opacity(visibili ? 1 : 0)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topLeading) { parete }
        .fondo {
            HStack(spacing: 0) {
                Lastra("Fine", secondaria: true, azione: chiudi).accessibilityIdentifier("fatto-fine")
                Lastra("Apri Foto") { if let u = URL(string: "photos-redirect://") { apri(u) } }
            }
        }
        .pagina()
        .task { disco = await Disco.aggiorna() }
        .task {
            // Un attimo per vedere il muro intero, poi si apre.
            if !fermo { try? await Task.sleep(for: .milliseconds(muro.isEmpty ? 350 : 250)) }
            withAnimation(fermo ? nil : .spring(response: 0.62, dampingFraction: 0.84)) { largo = true }
            withAnimation(.quieta.delay(fermo ? 0 : 0.45)) { visibili = true }
        }
    }

    /// Ogni fila parte un attimo dopo quella sopra: la spinta scende lungo il muro.
    private var parete: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(muro.enumerated()), id: \.offset) { n, i in
                let riga = n / Muro.colonne, colonna = n % Muro.colonne
                Image(uiImage: i).resizable().scaledToFill().frame(width: Muro.lato, height: Muro.lato).clipped()
                    .offset(x: CGFloat(colonna) * Muro.lato + (largo ? Misure.larghezza : 0), y: Muro.sopra + CGFloat(riga) * Muro.lato)
                    .animation(fermo ? nil : .spring(response: 0.62, dampingFraction: 0.9).delay(Double(riga) * 0.035), value: largo)
            }
        }.opacity(fermo && largo ? 0 : 1).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// La cifra di quello che si è liberato. È l'unica scritta che cambia forma: da ferma, si allarga fino al bordo.
struct CifraLarga: View {
    var testo: String
    var larga: Bool
    var body: some View {
        let t = Lettere.maiuscole(testo), ferma = Lettere.misura(t, alta: Misure.cifra, entro: Misure.piena)
        Parola(testo).fill(Color.inchiostro).frame(width: larga ? Misure.piena : ferma.width, height: Misure.cifra).padding(.bottom, t.contains(",") ? Misure.cifra * 0.14 : 0)
            .accessibilityElement().accessibilityLabel(testo).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("fatto")
    }
}
