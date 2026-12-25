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
                        Banda("Libera spazio", sotto: libreria.pesiPronti ? "fino a \(Formati.byte(libreria.piano.massimo)), scegli tu quanto" : "scegli tu quanto") { guida.libera(libreria) }
                            .accessibilityIdentifier("libera").matchedTransitionSource(id: "obiettivo", in: spazio).padding(.top, 18)
                    }
                    categorie
                    TitoloSezione("Alleggerisci un video")
                    strumento("Comprimi", "Stesso video, meno spazio", "arrow.down.right.and.arrow.up.left", "strumento-comprimi", .comprimi)
                    strumento("Taglia", "Tieni solo il pezzo che serve", "scissors", "strumento-taglia", .taglia)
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
            .navigationDestination(for: Attrezzo.self) { SchermataVideo(attrezzo: $0) }
            .navigationDestination(for: Altro.self) { a in
                switch a { case .posta: SchermataServizio(stanza: posta); case .drive: SchermataServizio(stanza: drive); case .file: SchermataFile(); case .contatti: SchermataContatti(); case .guida: SchermataGuida() }
            }
        }
        .onChange(of: percorso.isEmpty) { _, vuoto in guida.dentro = !vuoto }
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
            Titolo(Formati.byte(disco.libero), "liberi su \(Formati.byte(disco.totale))")
            Capienza(foto: libreria.pronta ? foto : nil, esatto: libreria.pesiPronti, occupati: occupati, totale: disco.totale)
            if quota <= 0.95 { Text("Molti originali stanno solo su iCloud: eliminandoli liberi soprattutto iCloud.").didascalia().fixedSize(horizontal: false, vertical: true).padding(.horizontal, Misure.margine).padding(.top, 12) }
        }.opacity(disco.totale == 0 ? 0 : 1)
    }

    // MARK: Che cosa togliere

    @ViewBuilder private var categorie: some View {
        let piene = ordine.filter { !libreria.inventario[$0].vuota }, foto = copertine(piene), s = libreria.scansione
        // L'analisi parla sempre da qui, su una riga sola: comparendo e sparendo non sposta le righe sotto il dito.
        TitoloSezione("Foto e video", s.visibile ? Self.frase(s) : piene.isEmpty ? (s.fase == .finita ? "Niente da rivedere." : " ") : "Qui dentro c'è quello che occupa di più.") { if s.visibile { ProgressView().tint(.inchiostro).accessibilityHidden(true) } }
            .accessibilityIdentifier("stato-analisi")
        ForEach(piene) { c in
            Button { percorso.append(c) } label: { RigaFoto(parola: c.parola, sotto: sotto(c), valore: libreria.pesiPronti ? Formati.byte(libreria.inventario[c].byte) : nil, foto: foto[c], nome: c.titolo) }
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

    /// Quante sono; quanto pesano sta a destra, e solo quando si sa: una cifra che cambia da sola non si può credere.
    private func sotto(_ c: Categoria) -> String {
        let p = libreria.inventario[c], n = libreria.conta(p.voci), scaduti = c == .screenshot ? p.voci.filter { libreria.scaduto($0) }.count : 0
        return switch c {
        case .copie: Formati.quanti(p.voci.count, "copia in più", "copie in più")
        case .simili: "\(Formati.numero(p.voci.count)) foto in più"
        case .screenshot where scaduti > 0: "\(Formati.numero(p.voci.count)) foto, \(Formati.quanti(scaduti, "scaduta", "scadute"))"
        default: Formati.elementi(foto: n.foto, video: n.video)
        }
    }

    private func strumento(_ t: String, _ s: String, _ simbolo: String, _ id: String, _ a: Attrezzo) -> some View {
        Button { percorso.append(a) } label: { RigaVoce(segno: .simbolo(simbolo), titolo: t, sotto: s) }.buttonStyle(Premuta()).accessibilityIdentifier(id)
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

/// L'iPhone da un bordo all'altro dello schermo: foto e video, le altre cose, il vuoto. Sotto c'è scritto quale è quale.
private struct Capienza: View {
    /// Manca finché le foto non sono state contate: allora si dice solo quanto è occupato.
    var foto: Int64?
    var esatto: Bool
    var occupati: Int64
    var totale: Int64
    private var altro: Int64 { occupati - (foto ?? 0) }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 0) { pezzo(foto ?? 0, .inchiostro); pezzo(altro, .altro); Rectangle().fill(Color.lastraDue) }.frame(width: Misure.larghezza, height: 26).animation(.quieta, value: foto)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { voci }
                VStack(alignment: .leading, spacing: 6) { voci }
            }.padding(.horizontal, Misure.margine)
        }.accessibilityElement(children: .ignore).accessibilityLabel(foto.map { "Foto e video occupano \(Peso.testo($0, esatto: esatto)), tutto il resto \(Formati.byte(altro))" } ?? "Occupati \(Formati.byte(occupati))")
    }
    @ViewBuilder private var voci: some View {
        if let foto { voce("Foto e video", Peso.testo(foto, esatto: esatto), .inchiostro); voce("Altro", Formati.byte(altro), .altro) } else { voce("Occupati", Formati.byte(occupati), .altro) }
    }
    private func pezzo(_ b: Int64, _ c: Color) -> some View { Rectangle().fill(c).frame(width: max(b > 0 ? 6 : 0, Misure.larghezza * min(1, max(0, Double(b) / Double(max(1, totale)))))) }
    private func voce(_ t: String, _ b: String, _ c: Color) -> some View {
        HStack(spacing: 7) { Rectangle().fill(c).frame(width: 11, height: 11); Text("\(t) \(b)").font(.subheadline.weight(.semibold)).foregroundStyle(Color.inchiostro).lineLimit(1) }
    }
}
