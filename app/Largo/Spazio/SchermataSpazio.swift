import SwiftUI
import Nucleo

/// Quanto spazio c'è davvero, secondo iOS.
struct Disco: Equatable {
    var totale: Int64 = 0, libero: Int64 = 0
    static func leggi() -> Disco {
        let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return Disco(totale: Int64(v?.volumeTotalCapacity ?? 0), libero: v?.volumeAvailableCapacityForImportantUsage ?? 0)
    }
    /// L'ultima misura: le schermate partono da questa. iOS ci mette un po' a rispondere, quindi si chiede in sottofondo.
    @MainActor private(set) static var noto = Disco()
    @MainActor static func aggiorna() async -> Disco { noto = await Task.detached(priority: .userInitiated) { leggi() }.value; return noto }
}

/// Quanto c'è di libero e che cosa si può togliere, dal più pesante. Le foto si vedono, il resto è un elenco.
struct SchermataSpazio: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.scenePhase) private var fase
    @State private var disco = Disco.noto
    @State private var percorso = NavigationPath()
    @State private var officina = Officina()
    @State private var posta = Stanza(.posta)
    @State private var drive = Stanza(.drive)
    @State private var ordine = Categoria.proposteInOrdine

    enum Altro: Hashable { case posta, drive, file, contatti, guida }

    var body: some View {
        NavigationStack(path: $percorso) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    capienza
                    if libreria.piano.massimo > 0 {
                        Lastra("Libera spazio") { guida.libera(libreria) }.accessibilityIdentifier("libera").matchedTransitionSource(id: "obiettivo", in: spazio)
                    }
                    categorie
                    TitoloSezione("Alleggerisci un video")
                    strumento("Comprimi", "Stesso video, meno spazio", "arrow.down.right.and.arrow.up.left", "strumento-comprimi") { officina.scegli(.comprimi) }
                    strumento("Taglia", "Tieni solo il pezzo che serve", "scissors", "strumento-taglia") { officina.scegli(.taglia) }
                    TitoloSezione("Posta, file e contatti")
                    riga("Gmail", stato(posta, "Newsletter, codici, allegati"), .marchio("Gmail"), .posta)
                    riga("Google Drive", stato(drive, "Doppi, grandi, fermi da anni"), .marchio("Drive"), .drive)
                    riga("File e download", "Grandi, vecchi e doppi", .simbolo("folder"), .file)
                    riga("Contatti doppi", "Unisci le schede ripetute", .simbolo("person.2"), .contatti)
                    riga("Le altre app", "Come svuotare WhatsApp, Safari, Telegram", .simbolo("square.grid.2x2"), .guida)
                }.padding(.bottom, Misure.sottoLeSchede)
            }
            .scrollIndicators(.hidden)
            .animation(.quieta, value: libreria.scansione.visibile)
            .accessibilityIdentifier("spazio")
            .pagina(sinistra: "Questo iPhone")
            .navigationDestination(for: Categoria.self) { c in
                switch c {
                case .copie: SchermataCopie()
                case .simili: SchermataGruppi()
                case .screenshot: SchermataSchermate()
                default: SchermataGriglia(categoria: c)
                }
            }
            .navigationDestination(for: Altro.self) { a in
                switch a { case .posta: SchermataServizio(stanza: posta); case .drive: SchermataServizio(stanza: drive); case .file: SchermataFile(); case .contatti: SchermataContatti(); case .guida: SchermataGuida() }
            }
        }
        .onChange(of: percorso.isEmpty) { _, vuoto in guida.dentro = !vuoto }
        .officina(officina)
        .task(id: "\(fase == .active)-\(libreria.edizione)") { if fase == .active { disco = await Disco.aggiorna() } }
        // Dal più pesante. Si riordina solo a lavoro finito o tornando qui: mentre guardi, le righe stanno ferme.
        .onAppear(perform: riordina).onChange(of: libreria.scansione.fase) { _, f in if f == .finita { riordina() } }.onChange(of: percorso.isEmpty) { _, vuoto in if vuoto { riordina() } }
    }

    private func riordina() {
        let i = libreria.inventario, base = Categoria.proposteInOrdine
        withAnimation(.quieta) { ordine = base.enumerated().sorted { (i[$0.element].byte, -$0.offset) > (i[$1.element].byte, -$1.offset) }.map(\.element) }
    }

    // MARK: Quanto c'è

    @ViewBuilder private var capienza: some View {
        let quota = libreria.quotaLocale ?? 1, k = quota > 0.95 ? 1 : quota, occupati = max(0, disco.totale - disco.libero)
        let foto = min(Int64(Double(libreria.byteLibreria) * k), occupati), via = min(foto, Int64(Double(libreria.inventario.daRivedere) * k))
        VStack(alignment: .leading, spacing: 0) {
            Nome(Formati.byte(disco.libero), alta: Misure.cifra)
            Text("liberi su \(Formati.byte(disco.totale))").font(.subheadline.weight(.medium)).padding(.top, 14)
            Capienza(altro: Double(occupati - foto) / Double(max(1, disco.totale)), foto: Double(foto) / Double(max(1, disco.totale))).padding(.top, 14)
            // Mentre analizza la frase lascia il posto all'avanzamento, nello stesso spazio: se la riga comparisse e sparisse, la lista salterebbe sotto il dito.
            let lavora = libreria.scansione.visibile, nota = disco.totale > 0 && foto > 0
            if lavora || nota { ZStack(alignment: .topLeading) {
                Text(" \n ").font(.subheadline.weight(.medium)).hidden().accessibilityHidden(true)
                if lavora { Analizzo().transition(.opacity) }
                if nota { Text("Foto e video occupano \(Formati.byte(foto).unito)" + (via > 0 ? ". Da rivedere ce ne sono \(Formati.byte(via).unito)." : ".") + (quota <= 0.95 ? " Molti originali stanno solo su iCloud: eliminandoli liberi soprattutto iCloud." : ""))
                    .font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true).opacity(lavora ? 0 : 1).accessibilityHidden(lavora) }
            }.padding(.vertical, 10) }
        }
        .foregroundStyle(Color.inchiostro).padding(.horizontal, Misure.margine).padding(.top, 12).padding(.bottom, 8).opacity(disco.totale == 0 ? 0 : 1)
        .accessibilityElement(children: .combine).accessibilityLabel("\(Formati.byte(disco.libero)) liberi su \(Formati.byte(disco.totale))")
    }

    // MARK: Che cosa togliere

    @ViewBuilder private var categorie: some View {
        let piene = ordine.filter { !libreria.inventario[$0].vuota }
        TitoloSezione("Foto e video")
        ForEach(piene) { c in
            Button { percorso.append(c) } label: { RigaFoto(parola: c.parola, sotto: sotto(c), foto: anteprime(c), nome: c.titolo) }
                .buttonStyle(Premuta()).accessibilityIdentifier("categoria-\(c.rawValue)")
        }
        if piene.isEmpty { Text(libreria.scansione.fase == .finita ? "Niente da rivedere fra foto e video." : "Appena trovo qualcosa compare qui.").font(.subheadline.weight(.medium)).padding(.horizontal, Misure.margine).padding(.vertical, 10) }
    }

    /// Di copie e simili si vede una foto per gruppo: due foto uguali accanto non dicono niente.
    private func anteprime(_ c: Categoria) -> [String] {
        switch c {
        case .simili: libreria.inventario.simili.sorted { $0.voci.count > $1.voci.count }.prefix(2).map(\.migliore)
        case .copie: libreria.inventario.copie.prefix(2).map(\.migliore)
        default: Array(libreria.inventario[c].voci.prefix(2))
        }
    }

    /// Prima quanto pesa, poi quante sono: qui si viene a cercare spazio.
    private func sotto(_ c: Categoria) -> String {
        let p = libreria.inventario[c], n = libreria.conta(p.voci), scaduti = c == .screenshot ? p.voci.filter { libreria.scaduto($0) }.count : 0
        let quante = switch c {
        case .copie: Formati.quanti(p.voci.count, "copia in più", "copie in più")
        case .simili: "\(Formati.numero(p.voci.count)) foto in più"
        case .screenshot where scaduti > 0: "\(Formati.numero(p.voci.count)) foto, \(Formati.quanti(scaduti, "scaduta", "scadute"))"
        default: Formati.elementi(foto: n.foto, video: n.video)
        }
        return "\(Formati.byte(p.byte)), \(quante)"
    }

    private func strumento(_ t: String, _ s: String, _ simbolo: String, _ id: String, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) { RigaVoce(segno: .simbolo(simbolo), titolo: t, sotto: s) }.buttonStyle(Premuta()).accessibilityIdentifier(id)
    }

    /// Quello che si sa senza chiedere niente: la posta si legge solo quando si apre.
    private func stato(_ s: Stanza, _ prima: String) -> String {
        guard Google.condiviso.collegati.contains(s.servizio) else { return prima + ". Da collegare" }
        let b = s.scrutinio.daVedere.reduce(0) { $0 + $1.byte }
        return s.fase == .legge ? "Sto leggendo" : b > 0 ? "\(Formati.byte(b)) da rivedere" : prima
    }

    private func riga(_ t: String, _ s: String, _ segno: RigaVoce.Segno, _ a: Altro) -> some View {
        Button { percorso.append(a) } label: { RigaVoce(segno: segno, titolo: t, sotto: s) }.buttonStyle(Premuta()).accessibilityIdentifier("altro-\(t)")
    }
}

/// L'iPhone da un capo all'altro: quello che occupano le altre cose, quello che occupano foto e video, e il vuoto.
private struct Capienza: View {
    var altro: Double, foto: Double
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 0) {
                Rectangle().fill(Color.lastraDue).frame(width: g.size.width * min(1, max(0, altro)))
                Rectangle().fill(Color.inchiostro).frame(width: g.size.width * min(1, max(0, foto)))
            }.frame(maxHeight: .infinity)
        }.frame(height: 16).overlay { Rectangle().strokeBorder(Color.inchiostro, lineWidth: 2) }.clipped().animation(.quieta, value: foto).accessibilityHidden(true)
    }
}

/// Avanzamento dell'analisi: compare solo mentre lavora.
struct Analizzo: View {
    @Environment(Libreria.self) private var libreria
    var body: some View {
        let s = libreria.scansione
        VStack(alignment: .leading, spacing: 10) {
            Text(frase(s)).font(.subheadline.weight(.medium)).monospacedDigit()
            // Nel confronto finale non si sa quanto manca: la linea resta piena invece di sparire e tornare.
            // Ogni fase ha la sua linea: cambiando fase riparte da capo, senza tornare indietro sotto gli occhi.
            Avanzamento(quota: s.totale == 0 ? 1 : s.quota).id(s.fase)
        }.foregroundStyle(Color.inchiostro).accessibilityElement(children: .combine)
    }

    private func frase(_ s: StatoScansione) -> String {
        let n = "\(Formati.numero(s.fatte)) di \(Formati.numero(s.totale))"
        return switch s.fase { case .peso: "Misuro lo spazio, \(n)"; case .sguardo: "Guardo le foto, \(n). Puoi già usare tutto."; case .lettura: "Leggo gli screenshot, \(n)"; default: "Cerco copie e scatti simili" }
    }
}
