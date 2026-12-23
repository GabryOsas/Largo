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

struct SchermataSpazio: View {
    var spazio: Namespace.ID
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.scenePhase) private var fase
    @State private var disco = Disco.noto
    @State private var percorso = NavigationPath()
    @State private var officina = Officina()

    enum Altro: Hashable { case file, contatti, guida }

    var body: some View {
        NavigationStack(path: $percorso) {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 22) {
                        Capienza(disco: disco)
                        if libreria.piano.massimo > 0 {
                            PulsanteGrande("Libera spazio") { guida.libera(libreria) }.accessibilityIdentifier("libera")
                                .matchedTransitionSource(id: "obiettivo", in: spazio)
                        }
                    }.padding(.top, 4).opacity(disco.totale == 0 ? 0 : 1)
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listSectionMargins(.top, 0)
                if libreria.scansione.visibile { Section { Analizzo() } }
                categorie
                Section("Video") {
                    voce("Comprimi", "Stesso video, meno spazio", "arrow.down.right.and.arrow.up.left", "strumento-comprimi") { officina.scegli(.comprimi) }
                    voce("Taglia", "Tieni solo il pezzo che serve", "scissors", "strumento-taglia") { officina.scegli(.taglia) }
                }.headerProminence(.increased)
                Section("Fuori dalle foto") {
                    riga("File e download", "Grandi, vecchi e doppi", "folder", .file)
                    riga("Contatti doppi", "Unisci le schede ripetute", "person.2", .contatti)
                    riga("Le altre app", "WhatsApp, Safari, Telegram", "square.grid.2x2", .guida)
                }.headerProminence(.increased)
            }
            .animation(.quieta, value: libreria.scansione.visibile)
            .navigationTitle("Spazio").toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(for: Categoria.self) { c in
                switch c {
                case .copie, .simili: SchermataGruppi(categoria: c)
                case .screenshot: SchermataSchermate()
                default: SchermataGriglia(categoria: c)
                }
            }
            .navigationDestination(for: Altro.self) { a in
                switch a { case .file: SchermataFile(); case .contatti: SchermataContatti(); case .guida: SchermataGuida() }
            }
            .accessibilityIdentifier("spazio")
        }
        .officina(officina)
        .task(id: "\(fase == .active)-\(libreria.edizione)") { if fase == .active { disco = await Disco.aggiorna() } }
    }

    private static let ordine: [Categoria] = [.proposte, .copie, .simili, .video, .screenshot, .registrazioni, .difettose, .ricevute, .servizio, .live]

    @ViewBuilder private var categorie: some View {
        let piene = Self.ordine.filter { !libreria.inventario[$0].vuota }
        if !piene.isEmpty {
            Section("Da rivedere") {
                ForEach(piene) { c in
                    NavigationLink(value: c) { RigaCategoria(categoria: c) }.accessibilityIdentifier("categoria-\(c.rawValue)")
                }
            }.headerProminence(.increased)
        } else if libreria.scansione.fase == .finita {
            Section { Text("Niente da rivedere fra foto e video.").foregroundStyle(.secondary) }
        }
    }

    private func etichetta(_ t: String, _ s: String, _ simbolo: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: simbolo).font(.title3).foregroundStyle(.blue).frame(width: 30)
            VStack(alignment: .leading, spacing: 1) { Text(t); Text(s).font(.subheadline).foregroundStyle(.secondary) }
        }.padding(.vertical, 3)
    }

    private func riga(_ t: String, _ s: String, _ simbolo: String, _ a: Altro) -> some View {
        NavigationLink(value: a) { etichetta(t, s, simbolo) }.accessibilityIdentifier("altro-\(t)")
    }

    private func voce(_ t: String, _ s: String, _ simbolo: String, _ id: String, _ azione: @escaping () -> Void) -> some View {
        Button(action: azione) {
            HStack { etichetta(t, s, simbolo); Spacer(minLength: 8); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }.contentShape(.rect)
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }
}

/// La cifra che interessa, e una barra sola per capire dove sta lo spazio e quanto se ne può riprendere.
private struct Capienza: View {
    var disco: Disco
    @Environment(Libreria.self) private var libreria
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        let quota = libreria.quotaLocale ?? 1
        let k = quota > 0.95 ? 1 : quota
        let foto = min(Int64(Double(libreria.byteLibreria) * k), max(0, disco.totale - disco.libero))
        let via = min(foto, Int64(Double(libreria.inventario.daRivedere) * k))
        let resto = max(0, disco.totale - disco.libero - foto)
        VStack(alignment: .leading, spacing: 0) {
            Text(Formati.byte(disco.libero)).font(.largo(50, .heavy)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
            Text("liberi su \(Formati.byte(disco.totale))").font(.title3).foregroundStyle(.secondary)
            BarraSpazio(parti: [(.resta, foto - via), (.libera, via), (Color(.systemGray3), resto)], totale: disco.totale).padding(.top, 18)
            let disposte = corpo.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            disposte {
                voce("Foto e video", foto, .resta)
                if via > 0 { voce("Superfluo", via, .libera) }
                voce("Tutto il resto", resto, Color(.systemGray3))
            }.padding(.top, 12)
            if quota <= 0.95 {
                Text("La tua libreria pesa \(Formati.byte(libreria.byteLibreria)), ma con Ottimizza spazio iPhone molti originali stanno solo su iCloud: eliminandoli liberi soprattutto iCloud.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.top, 14)
            }
        }
    }

    private func voce(_ t: String, _ b: Int64, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) { Circle().fill(c).frame(width: 9, height: 9); Text(t).font(.footnote).foregroundStyle(.secondary) }
            Text(Formati.byte(b)).font(.headline).contentTransition(.numericText())
        }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// La memoria del telefono, un pezzo per colore.
struct BarraSpazio: View {
    var parti: [(colore: Color, byte: Int64)]
    var totale: Int64
    var body: some View {
        GeometryReader { g in
            let vive = parti.filter { $0.byte > 0 }
            let u = max(1, g.size.width - CGFloat(vive.count) * 2) / CGFloat(max(1, totale))
            HStack(spacing: 2) {
                // Anche una parte piccola deve potersi vedere.
                ForEach(Array(vive.enumerated()), id: \.offset) { _, p in Rectangle().fill(p.colore).frame(width: max(5, CGFloat(p.byte) * u)) }
                Rectangle().fill(Color(.tertiarySystemFill))
            }
        }
        .frame(height: 22).clipShape(.rect(cornerRadius: 7, style: .continuous)).accessibilityHidden(true)
    }
}

/// Avanzamento dell'analisi, in una scheda sua: compare solo mentre lavora.
struct Analizzo: View {
    @Environment(Libreria.self) private var libreria
    var body: some View {
        let s = libreria.scansione
        VStack(alignment: .leading, spacing: 10) {
            Text(frase(s)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            // Nel confronto finale non si sa quanto manca: la barra resta piena invece di sparire e tornare.
            ProgressView(value: s.totale == 0 ? 1 : s.quota).tint(.blue)
        }.padding(.vertical, 6).accessibilityElement(children: .combine)
    }

    private func frase(_ s: StatoScansione) -> String {
        let n = "\(Formati.numero(s.fatte)) di \(Formati.numero(s.totale))"
        return switch s.fase { case .peso: "Misuro lo spazio, \(n)"; case .sguardo: "Guardo le foto, \(n). Puoi già usare tutto."; case .lettura: "Leggo gli screenshot, \(n)"; default: "Cerco copie e scatti simili" }
    }
}

/// Una foto della categoria, che cos'è, quante sono e quanto pesano.
private struct RigaCategoria: View {
    var categoria: Categoria
    @Environment(Libreria.self) private var libreria
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        let p = libreria.inventario[categoria]
        HStack(spacing: 14) {
            Miniatura(id: anteprima)
            VStack(alignment: .leading, spacing: 1) {
                Text(categoria.titolo)
                Text(sotto(p)).font(.subheadline).foregroundStyle(.secondary).minimumScaleFactor(0.85)
                if corpo.isAccessibilitySize { peso(p) }
            }
            if !corpo.isAccessibilitySize { Spacer(minLength: 8); peso(p) }
        }.lineLimit(corpo.isAccessibilitySize ? 2 : 1).accessibilityElement(children: .combine)
    }

    private func peso(_ p: Inventario.Parte) -> some View { Text(Formati.byte(p.byte)).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText()).layoutPriority(1) }

    private var anteprima: String? {
        switch categoria {
        case .simili: libreria.inventario.simili.max { $0.voci.count < $1.voci.count }?.migliore
        case .copie: libreria.inventario.copie.first?.migliore
        default: libreria.inventario[categoria].voci.first
        }
    }

    private func sotto(_ p: Inventario.Parte) -> String {
        let n = libreria.conta(p.voci), scaduti = categoria == .screenshot ? p.voci.filter { libreria.scaduto($0) }.count : 0
        return switch categoria {
        case .copie: "\(Formati.numero(p.voci.count)) in più, una resta"
        case .simili: "\(Formati.numero(p.voci.count)) in più, resta la migliore"
        case .live: "\(Formati.numero(p.voci.count)) con movimento"
        case .proposte: "\(Formati.elementi(foto: n.foto, video: n.video))"
        case .screenshot where scaduti > 0: "\(Formati.elementi(foto: n.foto, video: n.video)), \(Formati.numero(scaduti)) \(scaduti == 1 ? "scaduta" : "scadute")"
        default: Formati.elementi(foto: n.foto, video: n.video)
        }
    }
}
