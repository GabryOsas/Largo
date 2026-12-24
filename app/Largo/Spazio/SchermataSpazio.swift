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

/// Quanto c'è di libero e che cosa lo stringe: una riga per ogni cosa che si può togliere.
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

    enum Altro: Hashable { case posta, drive, file, contatti, guida }

    var body: some View {
        NavigationStack(path: $percorso) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    capienza
                    if libreria.piano.massimo > 0 {
                        Lastra("Fai largo") { guida.libera(libreria) }.accessibilityLabel("Libera spazio").accessibilityIdentifier("libera").matchedTransitionSource(id: "obiettivo", in: spazio)
                    }
                    categorie
                    TitoloSezione("Video").padding(.top, 8)
                    strumento("Comprimi", "Stesso video, meno spazio", pesanti.prefix(2), "strumento-comprimi") { officina.scegli(.comprimi) }
                    strumento("Taglia", "Tieni solo il pezzo che serve", pesanti.dropFirst(2).prefix(2), "strumento-taglia") { officina.scegli(.taglia) }
                    TitoloSezione("Fuori dalle foto").padding(.top, 8)
                    riga("Gmail", stato(posta, "Newsletter, codici, allegati"), "Posta", .posta, nome: "Gmail")
                    riga("Drive", stato(drive, "Doppi, grandi, fermi da anni"), "Faldoni", .drive, nome: "Google Drive")
                    riga("File", "Grandi, vecchi e doppi", "Cavi", .file, nome: "File e download")
                    riga("Contatti", "Unisci le schede ripetute", "Rubriche", .contatti, nome: "Contatti doppi")
                    riga("Le altre app", "WhatsApp, Safari, Telegram", nil, .guida, nome: "Le altre app")
                }.padding(.bottom, Misure.barra * 2 + 24)
            }
            .scrollIndicators(.hidden)
            .animation(.quieta, value: libreria.scansione.visibile)
            .accessibilityIdentifier("spazio")
            .pagina(sinistra: "Questo iPhone")
            .navigationDestination(for: Categoria.self) { c in
                switch c {
                case .copie, .simili: SchermataGruppi(categoria: c)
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
    }

    // MARK: Quanto c'è

    /// La cifra è larga quanto lo spazio libero; a stringerla sono le foto che si potrebbero togliere.
    @ViewBuilder private var capienza: some View {
        let quota = libreria.quotaLocale ?? 1, k = quota > 0.95 ? 1 : quota
        let foto = min(Int64(Double(libreria.byteLibreria) * k), max(0, disco.totale - disco.libero)), via = min(foto, Int64(Double(libreria.inventario.daRivedere) * k))
        VStack(alignment: .leading, spacing: 0) {
            RigaLarga(parola: Formati.byte(disco.libero), sotto: "liberi su \(Formati.byte(disco.totale))", quota: disco.totale == 0 ? 0 : Double(disco.libero) / Double(disco.totale), foto: superflue, grande: true)
                .accessibilityRemoveTraits(.isButton).opacity(disco.totale == 0 ? 0 : 1)
            // Mentre analizza la frase lascia il posto all'avanzamento, nello stesso spazio: se la riga comparisse e sparisse, la lista salterebbe sotto il dito.
            let lavora = libreria.scansione.visibile, nota = disco.totale > 0 && foto > 0
            if lavora || nota { ZStack(alignment: .topLeading) {
                Text(" \n ").font(.subheadline.weight(.medium)).hidden().accessibilityHidden(true)
                if lavora { Analizzo().transition(.opacity) }
                if nota { Text("Foto e video occupano \(Formati.byte(foto).unito)" + (via > 0 ? ", \(Formati.byte(via).unito) sono da rivedere." : ".") + (quota <= 0.95 ? " Molti originali stanno solo su iCloud: eliminandoli liberi soprattutto iCloud." : ""))
                    .font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true).opacity(lavora ? 0 : 1).accessibilityHidden(lavora) }
            }.padding(.horizontal, Misure.margine).padding(.vertical, 12) }
        }
    }

    private var superflue: [String] {
        let c = Self.ordine.first { !libreria.inventario[$0].vuota }
        return c.flatMap { anteprime($0).first }.map { [$0] } ?? libreria.fasce.first?.copertina.map { [$0] } ?? []
    }

    // MARK: Che cosa togliere

    private static let ordine: [Categoria] = [.proposte, .copie, .simili, .video, .screenshot, .registrazioni, .difettose, .ricevute, .servizio, .live]

    @ViewBuilder private var categorie: some View {
        let piene = Self.ordine.filter { !libreria.inventario[$0].vuota }
        ForEach(piene) { c in
            Button { percorso.append(c) } label: { RigaLarga(parola: c.parola, sotto: sotto(c), foto: anteprime(c), nome: c.titolo) }
                .buttonStyle(Premuta()).accessibilityIdentifier("categoria-\(c.rawValue)")
        }
        if piene.isEmpty, libreria.scansione.fase == .finita { Text("Niente da rivedere fra foto e video.").font(.subheadline.weight(.medium)).padding(Misure.margine) }
    }

    /// Di copie e simili si vede lo stesso gruppo una foto accanto all'altra: si capisce prima di leggere.
    private func anteprime(_ c: Categoria) -> [String] {
        switch c {
        case .simili: Array((libreria.inventario.simili.max { $0.voci.count < $1.voci.count }?.voci ?? []).prefix(3))
        case .copie: Array((libreria.inventario.copie.first?.voci ?? []).prefix(3))
        default: Array(libreria.inventario[c].voci.prefix(3))
        }
    }

    private func sotto(_ c: Categoria) -> String {
        let p = libreria.inventario[c], n = libreria.conta(p.voci), scaduti = c == .screenshot ? p.voci.filter { libreria.scaduto($0) }.count : 0
        return switch c {
        case .copie, .simili: "\(Formati.numero(p.voci.count)) in più, \(Formati.byte(p.byte))"
        case .screenshot where scaduti > 0: "\(Formati.numero(p.voci.count)), \(Formati.quanti(scaduti, "scaduto", "scaduti"))"
        default: "\(Formati.elementi(foto: n.foto, video: n.video)), \(Formati.byte(p.byte))"
        }
    }

    private var pesanti: [String] { libreria.voci.lazy.filter(\.video).sorted { $0.peso > $1.peso }.prefix(4).map(\.id) }

    private func strumento(_ t: String, _ s: String, _ foto: ArraySlice<String>, _ id: String, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) { RigaLarga(parola: t, sotto: s, foto: Array(foto)) }.buttonStyle(Premuta()).accessibilityIdentifier(id)
    }

    /// Quello che si sa senza chiedere niente: la posta si legge solo quando si apre.
    private func stato(_ s: Stanza, _ prima: String) -> String {
        guard Google.condiviso.collegati.contains(s.servizio) else { return "Da collegare" }
        let b = s.scrutinio.daVedere.reduce(0) { $0 + $1.byte }
        return s.fase == .legge ? "Sto leggendo" : b > 0 ? "\(Formati.byte(b)) da rivedere" : prima
    }

    private func riga(_ t: String, _ s: String, _ stampa: String?, _ a: Altro, nome: String) -> some View {
        Button { percorso.append(a) } label: { RigaLarga(parola: t, sotto: s, stampa: stampa, nome: nome) }.buttonStyle(Premuta()).accessibilityIdentifier("altro-\(nome)")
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
