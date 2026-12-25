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
                        Lastra("Libera spazio", sotto: libreria.pesiPronti ? "fino a \(Formati.byte(libreria.piano.massimo)), scegli tu quanto" : "scegli tu quanto") { guida.libera(libreria) }
                            .accessibilityIdentifier("libera").matchedTransitionSource(id: "obiettivo", in: spazio).padding(.horizontal, Misure.margine).padding(.top, 20)
                    }
                    categorie
                    TitoloSezione("Alleggerisci un video")
                    strumento("Comprimi", "Stesso video, meno spazio", "arrow.down.right.and.arrow.up.left", "strumento-comprimi") { officina.scegli(.comprimi) }
                    strumento("Taglia", "Tieni solo il pezzo che serve", "scissors", "strumento-taglia") { officina.scegli(.taglia) }
                    TitoloSezione("Posta, file e contatti")
                    riga("Gmail", stato(posta, "Newsletter, codici, allegati", daCollegare: "Da collegare, per la posta vecchia"), .marchio("Gmail"), .posta)
                    riga("Google Drive", stato(drive, "Doppi, grandi, fermi da anni", daCollegare: "Da collegare, per i file grandi"), .marchio("Drive"), .drive)
                    riga("File e download", "Grandi, vecchi e doppi", .simbolo("folder"), .file)
                    riga("Contatti doppi", "Unisci le schede ripetute", .simbolo("person.2"), .contatti)
                    riga("Le altre app", "Come svuotare WhatsApp e Safari", .simbolo("square.grid.2x2"), .guida)
                }.padding(.bottom, Misure.sottoLeSchede)
            }
            .scrollIndicators(.hidden)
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
        let foto = min(Int64(Double(libreria.byteLibreria) * k), occupati)
        VStack(alignment: .leading, spacing: 0) {
            Titolo(Formati.byte(disco.libero), "liberi su \(Formati.byte(disco.totale))", alta: Misure.cifra)
            Capienza(foto: foto, altro: occupati - foto, totale: disco.totale).padding(.horizontal, Misure.margine)
            if quota <= 0.95 { Text("Molti originali stanno solo su iCloud: eliminandoli liberi soprattutto iCloud.").didascalia().fixedSize(horizontal: false, vertical: true).padding(.horizontal, Misure.margine).padding(.top, 12) }
        }.opacity(disco.totale == 0 ? 0 : 1)
    }

    // MARK: Che cosa togliere

    @ViewBuilder private var categorie: some View {
        let piene = ordine.filter { !libreria.inventario[$0].vuota }, foto = copertine(piene), s = libreria.scansione
        // L'analisi parla sempre da qui, su una riga sola: comparendo e sparendo non sposta le righe sotto il dito.
        TitoloSezione("Foto e video", s.visibile ? Self.frase(s) : piene.isEmpty ? "Niente da rivedere." : "Qui dentro c'è quello che occupa di più.") { if s.visibile { ProgressView().tint(.inchiostro).accessibilityHidden(true) } }
            .accessibilityIdentifier("stato-analisi")
        ForEach(piene) { c in
            Button { percorso.append(c) } label: { RigaFoto(parola: c.parola, sotto: sotto(c), foto: foto[c], nome: c.titolo) }
                .buttonStyle(Premuta()).accessibilityIdentifier("categoria-\(c.rawValue)")
        }
    }

    private static func frase(_ s: StatoScansione) -> String {
        let n = "\(Formati.numero(s.fatte)) di \(Formati.numero(s.totale))"
        return switch s.fase { case .peso: "Misuro quanto pesano, \(n)"; case .sguardo: "Guardo le foto, \(n)"; case .lettura: "Leggo gli screenshot, \(n)"; default: "Cerco copie e scatti simili" }
    }

    /// Una foto per riga, mai la stessa in due righe.
    private func copertine(_ c: [Categoria]) -> [Categoria: String] {
        var usate = Set<String>(), esito: [Categoria: String] = [:]
        for x in c {
            let v = switch x {
            case .simili: libreria.inventario.simili.sorted { $0.voci.count > $1.voci.count }.prefix(8).map(\.migliore)
            case .copie: libreria.inventario.copie.prefix(8).map(\.migliore)
            default: Array(libreria.inventario[x].voci.prefix(12))
            }
            if let id = v.first(where: { !usate.contains($0) }) ?? v.first { usate.insert(id); esito[x] = id }
        }
        return esito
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
        // Finché i pesi sono stimati si dice solo quante sono: una cifra che cambia da sola non si può credere.
        return libreria.pesiPronti ? "\(Formati.byte(p.byte)), \(quante)" : quante
    }

    private func strumento(_ t: String, _ s: String, _ simbolo: String, _ id: String, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) { RigaVoce(segno: .simbolo(simbolo), titolo: t, sotto: s) }.buttonStyle(Premuta()).accessibilityIdentifier(id)
    }

    /// Quello che si sa senza chiedere niente: la posta si legge solo quando si apre.
    private func stato(_ s: Stanza, _ prima: String, daCollegare: String) -> String {
        guard Google.condiviso.collegati.contains(s.servizio) else { return daCollegare }
        let b = s.scrutinio.daVedere.reduce(0) { $0 + $1.byte }
        return s.fase == .legge ? "Sto leggendo" : b > 0 ? "\(Formati.byte(b)) da rivedere" : prima
    }

    private func riga(_ t: String, _ s: String, _ segno: RigaVoce.Segno, _ a: Altro) -> some View {
        Button { percorso.append(a) } label: { RigaVoce(segno: segno, titolo: t, sotto: s) }.buttonStyle(Premuta()).accessibilityIdentifier("altro-\(t)")
    }
}

/// L'iPhone da un capo all'altro: foto e video, le altre cose, il vuoto. Sotto c'è scritto quale è quale.
private struct Capienza: View {
    var foto: Int64, altro: Int64, totale: Int64
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { g in
                HStack(spacing: 2) { pezzo(foto, g.size.width, 1); pezzo(altro, g.size.width, 0.5); Rectangle().fill(Color.inchiostro.opacity(0.16)) }
            }.frame(height: 18).clipShape(.rect(cornerRadius: 6))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { voce("Foto e video", foto, 1); voce("Altro", altro, 0.5) }
                VStack(alignment: .leading, spacing: 6) { voce("Foto e video", foto, 1); voce("Altro", altro, 0.5) }
            }
        }.animation(.quieta, value: foto).accessibilityElement(children: .ignore).accessibilityLabel("Foto e video occupano \(Formati.byte(foto)), tutto il resto \(Formati.byte(altro))")
    }
    private func pezzo(_ b: Int64, _ larga: CGFloat, _ o: Double) -> some View { Rectangle().fill(Color.inchiostro.opacity(o)).frame(width: max(b > 0 ? 7 : 0, larga * min(1, max(0, Double(b) / Double(max(1, totale)))))) }
    private func voce(_ t: String, _ b: Int64, _ o: Double) -> some View {
        HStack(spacing: 7) { RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color.inchiostro.opacity(o)).frame(width: 12, height: 12); Text("\(Text(t).fontWeight(.semibold)) \(Formati.byte(b))").font(.subheadline).foregroundStyle(Color.inchiostro).lineLimit(1) }
    }
}
