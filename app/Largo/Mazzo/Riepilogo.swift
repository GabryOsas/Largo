import SwiftUI
import Nucleo

/// Il muro delle foto: quattro per riga, sotto il titolo.
@MainActor enum Muro {
    static let colonne = 4, lato = Misure.lato(4), alto = Misure.alto(4)
    /// Dove comincia di solito, contando dalla testata.
    static let sopra: CGFloat = 109
}

/// Tutto quello che sta per essere eliminato, sotto gli occhi, prima che succeda. Togliendo la spunta una foto resta; rimettendola, se ne va con le altre.
struct Riepilogo: View {
    /// Le foto passate in una sessione; senza, tutte quelle segnate.
    var sessione: [String]?
    var titolo = Riepilogo.parola
    static let parola = "Da eliminare"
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

    /// Dove cominciano le foto: la schermata finale le ritrova allo stesso posto.
    @State private var sopra = Muro.sopra

    private struct Esito { var pulizia: Libreria.Pulizia, muro: [UIImage] }
    private var segnate: [String] { ferme ?? lista.filter { libreria.scelta($0) == .elimina } }

    var body: some View {
        if let esito { Fatto(pulizia: esito.pulizia, muro: esito.muro, sopra: sopra, chiudi: fine) } else {
            let segnate = segnate
            ScrollView {
                VStack(spacing: 0) {
                    testata(segnate).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sopra = $0 }
                    LazyVGrid(columns: Misure.griglia(Muro.colonne), spacing: Misure.filo) {
                        ForEach(lista, id: \.self) { id in
                            let si = ferme != nil || libreria.scelta(id) == .elimina
                            Casella(id: id, segnata: si, sbiadita: !si) { cambia([id], si ? .tieni : .elimina) }
                        }
                    }
                    .padding(.horizontal, Misure.margine)
                    if altre > 0 { Tasto("Mostra le altre \(Formati.numero(altre)) già segnate") { withAnimation(movimento) { tutte = true; lista += libreria.cestino.filter { !lista.contains($0) } } }.frame(maxWidth: .infinity, alignment: .leading).padding(Misure.margine) }
                }.padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .fondo { piede(segnate) }
            .modifier(Testa(titolo: titolo, dopo: titolo == Self.parola, indietro: indietro, fine: fine))
            .onAppear { if lista.isEmpty { lista = sessione?.filter { libreria.scelta($0) == .elimina } ?? libreria.cestino } }
            .alert("Eliminazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        }
    }

    /// A sinistra si torna sempre indietro. Alla fine di un mazzo c'è anche Chiudi, che lascia tutto segnato per un'altra volta.
    private struct Testa: ViewModifier {
        var titolo: String
        var dopo: Bool
        var indietro: (() -> Void)?
        var fine: () -> Void
        func body(content: Content) -> some View {
            if let indietro { content.pagina(titolo, dopo: dopo, indietro: "Ultima foto", id: "riepilogo-indietro", torna: indietro) { Comando("Chiudi", azione: fine).accessibilityIdentifier("riepilogo-chiudi") } }
            else { content.pagina(titolo, dopo: dopo, indietro: "Indietro", id: "riepilogo-chiudi", torna: fine) }
        }
    }

    private var movimento: Animation? { fermo ? nil : .quieta }
    private var altre: Int { sessione == nil || tutte ? 0 : libreria.cestino.filter { !lista.contains($0) }.count }

    private func fine() { chiudi?() ?? esci() }
    private func cambia(_ ids: [String], _ s: Scelta) { guard ferme == nil else { return }; Vibra.tieni(); withAnimation(movimento) { libreria.correggi(ids, s) } }

    private func testata(_ segnate: [String]) -> some View {
        let n = libreria.conta(segnate), peso = Formati.byte(libreria.peso(segnate).byte)
        return Titolo(Self.parola, segnate.isEmpty ? "Niente. Restano tutte." : "\(Formati.elementi(foto: n.foto, video: n.video)), \(peso). " + (segnate.count > 1 ? "Tocca quelle che vuoi tenere." : n.video == 1 ? "Toccalo per tenerlo." : "Toccala per tenerla."))
    }

    /// Che fine fanno i doppioni: ne resta sempre uno, oppure lo si dice con il rimedio accanto.
    @ViewBuilder private func avviso(_ segnate: [String]) -> some View {
        let p = libreria.persi(segnate)
        if !p.isEmpty {
            Striscia {
                Text(p.count == 1 ? (p[0].stessaImmagine ? "Di una foto elimini tutte le copie." : "Di un gruppo di foto simili non ne resta nessuna.") : "Di \(Formati.numero(p.count)) gruppi non resta nessuna foto.").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Tasto(p.count == 1 ? "Tienine una" : "Una per gruppo") { cambia(p.map(\.migliore), .tieni) }.accessibilityIdentifier("tieni-una")
            }
        } else if libreria.doppioni(fra: segnate) {
            Striscia { Text("Di ogni gruppo di doppioni resta almeno una foto.").font(.subheadline.weight(.semibold)).accessibilityIdentifier("resta-una") }
        }
    }

    @ViewBuilder private func piede(_ segnate: [String]) -> some View {
        let n = libreria.conta(segnate)
        avviso(segnate)
        // Cambiare idea su tutto è un tocco solo, e si torna indietro nello stesso punto.
        if segnate.isEmpty {
            Lastre(Lastra("Fine", id: "conferma-elimina", azione: fine), Lastra("Rimetti", sotto: "tutte da eliminare", .chiara, id: "rimetti-tutte") { cambia(lista, .elimina) })
        } else {
            let quante = Formati.elementi(foto: n.foto, video: n.video), dove = "30 giorni in Eliminati di recente"
            Lastre(Lastra("Elimina \(Formati.numero(segnate.count))", sotto: dove, .rossa, id: "conferma-elimina", detto: "Elimina \(quante), \(dove)", lavora: ferme != nil) { elimina(segnate) },
                   Lastra("Tieni", sotto: segnate.count == 1 ? "non eliminare" : "tutte e \(Formati.numero(segnate.count))", id: "tieni-tutte", spenta: ferme != nil) { cambia(segnate, .tieni) })
        }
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

/// Una foto in una griglia, con il segno di scelta nell'angolo.
struct Casella: View {
    var id: String
    var segnata: Bool
    var colonne = 4
    /// La foto resta in vista ma non fa più parte di quelle da eliminare.
    var sbiadita = false
    /// Rosso solo se scegliere vuol dire eliminare.
    var rosso = true
    var etichetta: String?
    var azione: () -> Void
    @Environment(Libreria.self) private var libreria

    var body: some View {
        let v = libreria.voce(id), t = etichetta ?? (v?.video == true ? Formati.durata(v!.durata) : nil), aria: CGFloat = 5
        Button(action: azione) {
            Foto(id: id).opacity(sbiadita ? 0.4 : 1).frame(width: Misure.lato(colonne), height: Misure.alto(colonne))
                .overlay(alignment: .bottomLeading) { if let t { Targa(t).padding(.leading, aria).padding(.bottom, aria).padding(.trailing, 24 + aria * 2) } }
                .overlay(alignment: .bottomTrailing) { Segno(si: segnata, rosso: rosso).padding(aria) }
                .clipShape(.rect(cornerRadius: Misure.angolo)).contentShape(.rect)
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
    /// Dove stavano, contando dalla testata.
    var sopra = Muro.sopra
    var chiudi: () -> Void
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var largo = false
    @State private var visibili = false

    /// Le miniature che riempiono lo schermo, prese prima di eliminare.
    static func muro(_ ids: [String], _ l: Libreria) async -> [UIImage] { await Immagini.miniature(ids.prefix(24).compactMap { l.asset[$0] }, lato: Muro.alto * 2.4) }

    var body: some View {
        ScrollView {
            CifraLarga(testo: Formati.byte(pulizia.byte), sotto: "\(Formati.elementi(foto: pulizia.foto, video: pulizia.video)) in Eliminati di recente", larga: largo)
            SvuotaRecenti(byte: pulizia.byte).opacity(visibili ? 1 : 0).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topLeading) { parete }
        .fondo { SvuotaRecenti.Comandi(fine: chiudi) }
        .pagina()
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
                Image(uiImage: i).resizable().scaledToFill().frame(width: Muro.lato, height: Muro.alto).clipShape(.rect(cornerRadius: Misure.angolo))
                    .offset(x: Misure.margine + CGFloat(colonna) * (Muro.lato + Misure.filo) + (largo ? Misure.larghezza : 0), y: sopra + CGFloat(riga) * (Muro.alto + Misure.filo))
                    .animation(fermo ? nil : .spring(response: 0.62, dampingFraction: 0.9).delay(Double(riga) * 0.035), value: largo)
            }
        }.opacity(fermo && largo ? 0 : 1).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Quanto si è liberato, al posto del titolo: le lettere partono strette e si allargano fino al bordo, nel posto che le foto hanno lasciato.
struct CifraLarga: View {
    var testo: String
    var sotto: String
    var larga: Bool
    var body: some View {
        let m = Piena.misura(testo, alta: Misure.titolo, entro: Misure.piena), stretta = Lettere.estremi(Lettere.maiuscole(testo)).stretta * m.height
        VStack(alignment: .leading, spacing: 11) {
            Parola(testo).fill(Color.inchiostro).frame(width: larga ? m.width : min(m.width, stretta), height: m.height).padding(.bottom, testo.contains(",") ? m.height * 0.12 : 0)
                .accessibilityElement().accessibilityLabel(testo).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("fatto")
            Text(sotto).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }.foregroundStyle(Color.inchiostro).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 4).padding(.bottom, 14)
    }
}
