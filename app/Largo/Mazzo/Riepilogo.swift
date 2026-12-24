import SwiftUI
import Nucleo

/// Il muro delle foto: quattro per riga, e in alto a sinistra il posto di due per due che il numero si è già preso.
@MainActor enum Muro {
    static let lato = Misure.larghezza / 4
    static let stretto = Misure.larghezza / 2 - Misure.margine * 2
    /// Dove sta la foto numero `n`.
    static func posto(_ n: Int) -> (riga: Int, colonna: Int) { n < 4 ? (n / 2, 2 + n % 2) : (2 + (n - 4) / 4, (n - 4) % 4) }

    enum Cella: Identifiable { case vuota(Int), foto(String); var id: String { switch self { case let .vuota(n): "vuota-\(n)"; case let .foto(x): x } } }
    static func celle(_ f: [String]) -> [Cella] {
        func coppia(_ da: Int) -> [Cella] { (da..<da + 2).map { $0 < f.count ? .foto(f[$0]) : .vuota(10 + $0) } }
        return [.vuota(0), .vuota(1)] + coppia(0) + [.vuota(2), .vuota(3)] + coppia(2) + f.dropFirst(4).map(Cella.foto)
    }
}

/// Tutto quello che sta per essere eliminato, sotto gli occhi, prima che succeda.
struct Riepilogo: View {
    /// Le foto viste in una sessione; senza, mostra tutte quelle segnate.
    var sessione: [String]?
    var titolo = "Da eliminare"
    var indietro: (() -> Void)?
    var chiudi: (() -> Void)?
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @Environment(\.dynamicTypeSize) private var corpo
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var lista: [String] = []
    /// Quello a cui hai detto Tieni qui dentro, un tocco per volta: escono subito dalla lista e si possono rimettere.
    @State private var tenute: [[String]] = []
    @State private var tutte = false
    /// Mentre iOS elimina il muro resta com'è: le foto non devono sparire prima di uscire di scena.
    @State private var ferme: [String]?
    @State private var guaio: String?
    @State private var esito: Esito?

    private struct Esito { var pulizia: Libreria.Pulizia, muro: [UIImage] }
    private var segnate: [String] { ferme ?? lista.filter { libreria.scelta($0) == .elimina } }

    var body: some View {
        if let esito { Fatto(pulizia: esito.pulizia, muro: esito.muro, varco: Casella.varco(.cestino, Muro.lato), chiudi: fine) } else {
            let segnate = segnate
            ScrollView {
                VStack(spacing: 0) {
                    if corpo.isAccessibilitySize { cifra(segnate, larga: Misure.piena).padding(.bottom, 20) }
                    LazyVGrid(columns: Misure.colonne(4).map { GridItem(.fixed($0), spacing: 0) }, spacing: 0) {
                        ForEach(corpo.isAccessibilitySize ? segnate.map(Muro.Cella.foto) : Muro.celle(segnate)) { c in
                            switch c {
                            case .vuota: Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
                            case let .foto(id): Casella(id: id, stato: .cestino) { tieni([id]) }.transition(.opacity)
                            }
                        }
                    }
                    .overlay(alignment: .topLeading) { if !corpo.isAccessibilitySize { cifra(segnate, larga: Muro.stretto).frame(width: Misure.larghezza / 2, alignment: .leading).allowsHitTesting(false) } }
                    if altre > 0 { Comando("Mostra anche le altre \(Formati.numero(altre)) già segnate") { withAnimation(movimento) { tutte = true; lista += libreria.cestino.filter { !lista.contains($0) } } }.padding(.vertical, 12) }
                }
            }
            .scrollIndicators(.hidden)
            .fondo { piede(segnate) }
            .pagina(titolo, indietro: "Chiudi", id: "riepilogo-chiudi", torna: fine) { if let indietro { Comando("Annulla l'ultima", azione: indietro) } }
            .onAppear { if lista.isEmpty { lista = sessione?.filter { libreria.scelta($0) == .elimina } ?? libreria.cestino } }
            .alert("Eliminazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        }
    }

    private var movimento: Animation? { fermo ? nil : .gesto }
    private var altre: Int { sessione == nil || tutte ? 0 : libreria.cestino.filter { !lista.contains($0) }.count }

    private func fine() { chiudi?() ?? esci() }
    private func tieni(_ ids: [String]) { guard ferme == nil else { return }; Vibra.tieni(); withAnimation(movimento) { libreria.correggi(ids, .tieni); tenute.append(ids) } }
    private func rimetti() { if let u = tenute.last { Vibra.tieni(); withAnimation(movimento) { libreria.correggi(u, .elimina); tenute.removeLast() } } }

    private func cifra(_ segnate: [String], larga: CGFloat) -> some View {
        let n = libreria.conta(segnate), t = segnate.isEmpty ? "0 MB" : Formati.byte(libreria.peso(segnate).byte)
        // Che fine fanno si legge sempre: nel titolo, oppure qui quando il titolo è un mese o un traguardo.
        let sorte = titolo == "Da eliminare" ? "" : " da eliminare"
        let frase = segnate.isEmpty ? "Le hai tenute tutte." : "\(Formati.elementi(foto: n.foto, video: n.video))\(sorte). " + (segnate.count > 1 ? "Tocca quelle che vuoi tenere." : n.video == 1 ? "Toccalo per tenerlo." : "Toccala per tenerla.")
        return VStack(alignment: .leading, spacing: 0) {
            Parola(t).fill(Color.inchiostro).frame(width: larga, height: 74)
            Text(frase)
                .font(.subheadline.weight(.semibold)).minimumScaleFactor(0.75).frame(maxWidth: larga, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.top, 26)
        }
        .padding(.leading, Misure.margine).padding(.top, 18).accessibilityElement(children: .combine).accessibilityLabel("\(t). \(frase)")
    }

    /// Che fine fanno i doppioni: ne resta sempre uno, oppure lo si dice con il rimedio accanto.
    @ViewBuilder private func avviso(_ segnate: [String]) -> some View {
        let p = libreria.persi(segnate)
        if !p.isEmpty {
            HStack(spacing: 12) {
                Text(p.count == 1 ? (p[0].stessaImmagine ? "Di una foto elimini tutte le copie." : "Di un gruppo di foto simili non ne resta nessuna.") : "Di \(Formati.numero(p.count)) gruppi non resta nessuna foto.").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Comando(p.count == 1 ? "Tienine una" : "Una per gruppo") { tieni(p.map(\.migliore)) }.accessibilityIdentifier("tieni-una")
            }.padding(.horizontal, Misure.margine)
        } else if libreria.doppioni(fra: segnate) {
            Text("Di ogni gruppo di doppioni resta almeno una foto.").didascalia().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).accessibilityIdentifier("resta-una")
        }
    }

    @ViewBuilder private func piede(_ segnate: [String]) -> some View {
        let n = libreria.conta(segnate)
        VStack(alignment: .leading, spacing: 2) {
            if !tenute.isEmpty { let t = libreria.conta(tenute.joined()); RigaAnnulla(testo: "Hai tenuto \(Formati.elementi(foto: t.foto, video: t.video))", azione: rimetti) }
            avviso(segnate)
            if !segnate.isEmpty { Text("\(segnate.count == 1 ? "Resta" : "Restano") 30 giorni in Eliminati di recente.").didascalia().padding(.horizontal, Misure.margine) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
        Lastra(segnate.isEmpty ? "Fine" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video))", ruolo: segnate.isEmpty ? nil : .destructive, lavora: ferme != nil) {
            if segnate.isEmpty { fine() } else { elimina(segnate) }
        }.accessibilityIdentifier("conferma-elimina")
    }

    private func elimina(_ ids: [String]) {
        ferme = ids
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

/// Una foto quadrata in una griglia: da eliminare, oppure da scegliere. Scegliendola si sposta e nel varco si legge che fine fa.
struct Casella: View {
    var id: String
    enum Stato { case cestino, scelta, libera }
    var stato: Stato
    var etichetta: String?
    /// Che cosa si legge nel varco: rosso solo se sceglierla vuol dire eliminarla.
    var segno = "Via"
    var azione: () -> Void
    @Environment(Libreria.self) private var libreria
    @Environment(\.accessibilityReduceMotion) private var fermo

    /// Nel riepilogo il segno ce l'hanno tutte: il varco è più stretto, così le foto si riconoscono.
    static func varco(_ s: Stato, _ lato: CGFloat) -> CGFloat { switch s { case .cestino: (lato * 0.24).rounded(); case .scelta: (lato * 0.34).rounded(); case .libera: 0 } }

    var body: some View {
        let v = libreria.voce(id), t = etichetta ?? (v?.video == true ? Formati.durata(v!.durata) : nil)
        Button(action: azione) {
            GeometryReader { g in
                let varco = Self.varco(stato, g.size.width)
                ZStack(alignment: .leading) {
                    Color.carta
                    Foto(id: id).overlay(alignment: .bottomTrailing) { if let t { Targa(t) } }.frame(width: g.size.width, height: g.size.height).offset(x: -varco)
                    if varco > 0 { Varco(testo: segno, colore: segno == "Via" ? .via : .inchiostro, aperto: varco, alto: g.size.height - (stato == .cestino ? 10 : 0)).offset(x: g.size.width - varco).transition(.move(edge: .trailing)) }
                }.animation(fermo ? nil : .gesto, value: stato == .scelta)
            }
            .aspectRatio(1, contentMode: .fit).clipped().contentShape(.rect)
        }
        .buttonStyle(Premuta())
        .contextMenu { Button(stato == .cestino ? "Tieni" : stato == .scelta ? "Deseleziona" : "Seleziona", action: azione) } preview: { Anteprima(id: id).environment(libreria) }
        .accessibilityLabel([v?.video == true ? "Video" : "Foto", v?.data?.giornoCompleto, v?.testoPeso, etichetta].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(stato == .cestino ? "Da eliminare" : stato == .scelta ? "Selezionata" : "Non selezionata")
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

/// Lo spazio si apre: il numero si allarga e spinge fuori le foto. Poi l'unico passo che iOS lascia a te.
struct Fatto: View {
    var pulizia: Libreria.Pulizia
    /// Le foto appena eliminate, com'erano sullo schermo.
    var muro: [UIImage] = []
    /// Se accanto a ogni foto c'era già scritto Via, esce di scena con lei.
    var varco: CGFloat = 0
    var chiudi: () -> Void
    @Environment(\.openURL) private var apri
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var disco = Disco.noto
    @State private var largo = false
    @State private var visibili = false

    private static let passi = ["In Foto apri Raccolte", "Scorri in fondo a Eliminati di recente", "Tocca Seleziona, i tre puntini, Elimina tutto"]

    /// Le miniature che riempiono lo schermo, prese prima di eliminare.
    static func muro(_ ids: [String], _ l: Libreria) async -> [UIImage] { await Immagini.miniature(ids.prefix(28).compactMap { l.asset[$0] }, lato: Muro.lato * 2) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Parola(Formati.byte(pulizia.byte)).fill(Color.inchiostro).frame(width: largo ? Misure.piena : Muro.stretto, height: 74).padding(.top, 18)
                    .accessibilityElement().accessibilityLabel(Formati.byte(pulizia.byte)).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("fatto")
                Text("\(Formati.elementi(foto: pulizia.foto, video: pulizia.video)) in Eliminati di recente").font(.subheadline.weight(.semibold)).padding(.top, 26)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Per avere subito lo spazio").font(.body.weight(.bold)).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
                    ForEach(Array(Self.passi.enumerated()), id: \.offset) { i, p in Passo(numero: i + 1, testo: p) }
                    // Con pochi megabyte le due cifre sarebbero uguali: il confronto si mostra solo quando dice qualcosa.
                    Text((Formati.byte(disco.libero) == Formati.byte(disco.libero + pulizia.byte) ? "" : "Adesso hai \(Formati.byte(disco.libero)) liberi, dopo \(Formati.byte(disco.libero + pulizia.byte)). ") + "Altrimenti iOS lo fa da solo fra 30 giorni.").didascalia().padding(.top, 6)
                }.padding(.top, 56).opacity(visibili ? 1 : 0)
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
                let p = Muro.posto(n)
                Image(uiImage: i).resizable().scaledToFill().frame(width: Muro.lato, height: Muro.lato).clipped().offset(x: -varco)
                    .overlay(alignment: .trailing) { if varco > 0 { Color.carta.frame(width: varco).overlay { Varco(testo: "Via", colore: .via, aperto: varco, alto: Muro.lato - 10) } } }
                    .frame(width: Muro.lato, height: Muro.lato).clipped()
                    .offset(x: CGFloat(p.colonna) * Muro.lato + (largo ? Misure.larghezza : 0), y: CGFloat(p.riga) * Muro.lato)
                    .animation(fermo ? nil : .spring(response: 0.62, dampingFraction: 0.9).delay(Double(p.riga) * 0.035), value: largo)
            }
        }.opacity(fermo && largo ? 0 : 1).allowsHitTesting(false).accessibilityHidden(true)
    }
}
