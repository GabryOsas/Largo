import SwiftUI
import Nucleo

/// Quanto spazio c'è davvero, secondo iOS.
struct Disco: Equatable {
    var totale: Int64 = 0, libero: Int64 = 0
    static func leggi() -> Disco {
        let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return Disco(totale: Int64(v?.volumeTotalCapacity ?? 0), libero: v?.volumeAvailableCapacityForImportantUsage ?? 0)
    }
}

struct SchermataSpazio: View {
    @Environment(Libreria.self) private var libreria
    @Environment(\.scenePhase) private var fase
    @State private var disco = Disco.leggi()
    @State private var percorso = NavigationPath()

    enum Altro: Hashable { case file, contatti, guida }

    var body: some View {
        NavigationStack(path: $percorso) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Capienza(disco: disco)
                    Analizzo()
                    categorie
                    altro
                }.padding(.bottom, 30)
            }
            .navigationTitle("Spazio").toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(for: Categoria.self) { c in
                switch c {
                case .copie, .simili: SchermataGruppi(categoria: c)
                default: SchermataGriglia(categoria: c)
                }
            }
            .navigationDestination(for: Altro.self) { a in
                switch a { case .file: SchermataFile(); case .contatti: SchermataContatti(); case .guida: SchermataGuida() }
            }
            .accessibilityIdentifier("spazio")
        }
        .onChange(of: fase) { _, f in if f == .active { disco = Disco.leggi() } }
        .onChange(of: libreria.edizione) { disco = Disco.leggi() }
    }

    private static let ordine: [Categoria] = [.proposte, .copie, .simili, .video, .screenshot, .registrazioni, .difettose, .ricevute, .servizio, .live]

    @ViewBuilder private var categorie: some View {
        let piene = Self.ordine.filter { !libreria.inventario[$0].vuota }
        if !piene.isEmpty {
            HStack(alignment: .firstTextBaseline) {
                Text("Da rivedere").font(.largo(.title2))
                Spacer()
                if libreria.inventario.daRivedere > 0 { Text(Formati.byte(libreria.inventario.daRivedere)).font(.largo(.title2)).contentTransition(.numericText()) }
            }.padding(.horizontal, Misure.margine).padding(.top, 34).padding(.bottom, 14).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            ForEach(piene) { c in
                NavigationLink(value: c) { RigaCategoria(categoria: c) }.buttonStyle(Premuta()).accessibilityIdentifier("categoria-\(c.rawValue)")
            }
        } else if libreria.scansione.fase == .finita {
            Text("Niente da rivedere fra foto e video.").foregroundStyle(.secondary).padding(.horizontal, Misure.margine).padding(.top, 34)
        }
    }

    private var altro: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Fuori dalle foto").font(.largo(.title2)).padding(.top, 26).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
            riga("File e download", "Grandi, vecchi e doppi", .file)
            Divider()
            riga("Contatti doppi", "Unisci le schede ripetute", .contatti)
            Divider()
            riga("Le altre app", "WhatsApp, Safari, Telegram e così via", .guida)
        }.padding(.horizontal, Misure.margine)
    }

    private func riga(_ t: String, _ s: String, _ a: Altro) -> some View {
        NavigationLink(value: a) {
            HStack {
                VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(s).font(.subheadline).foregroundStyle(.secondary) }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }.padding(.vertical, 14).contentShape(.rect)
        }.buttonStyle(.plain).accessibilityIdentifier("altro-\(t)")
    }
}

/// La cifra che interessa, e una barra sola per capirla.
private struct Capienza: View {
    var disco: Disco
    @Environment(Libreria.self) private var libreria

    var body: some View {
        let quota = libreria.quotaLocale ?? 1
        let foto = min(Int64(Double(libreria.byteLibreria) * (quota > 0.95 ? 1 : quota)), max(0, disco.totale - disco.libero))
        let resto = max(0, disco.totale - disco.libero - foto)
        VStack(alignment: .leading, spacing: 0) {
            Text(Formati.byte(disco.libero)).font(.largo(56, .black)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
            Text("liberi su \(Formati.byte(disco.totale))").font(.title3).foregroundStyle(.secondary)
            GeometryReader { g in
                let u = max(1, g.size.width - 4) / CGFloat(max(1, disco.totale))
                HStack(spacing: 2) {
                    Rectangle().fill(.primary).frame(width: max(foto > 0 ? 3 : 0, CGFloat(foto) * u))
                    Rectangle().fill(Color(.systemGray2)).frame(width: max(0, CGFloat(resto) * u))
                    Rectangle().fill(Color(.systemFill))
                }
            }.frame(height: 26).clipShape(.rect(cornerRadius: 7, style: .continuous)).padding(.top, 20).accessibilityHidden(true)
            HStack(alignment: .top) {
                voce("Foto e video", foto, .primary)
                Spacer()
                voce("Tutto il resto", resto, Color(.systemGray2))
                Spacer()
            }.padding(.top, 12)
            if quota <= 0.95 {
                Text("La tua libreria pesa \(Formati.byte(libreria.byteLibreria)), ma con Ottimizza spazio iPhone molti originali stanno solo su iCloud: eliminandoli liberi soprattutto iCloud.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.top, 14)
            }
        }.padding(.horizontal, Misure.margine).padding(.top, 10)
    }

    private func voce(_ t: String, _ b: Int64, _ c: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Rectangle().fill(c).frame(width: 10, height: 10).clipShape(.rect(cornerRadius: 2.5))
            VStack(alignment: .leading, spacing: 1) { Text(t).font(.subheadline).foregroundStyle(.secondary); Text(Formati.byte(b)).font(.headline).contentTransition(.numericText()) }
        }.accessibilityElement(children: .combine)
    }
}

/// Avanzamento dell'analisi: compare solo mentre lavora.
struct Analizzo: View {
    @Environment(Libreria.self) private var libreria
    var body: some View {
        let s = libreria.scansione
        if s.attiva, s.totale > 0 {
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: s.quota).tint(.primary)
                Text(frase(s)).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            }.padding(.horizontal, Misure.margine).padding(.top, 26).accessibilityElement(children: .combine)
        }
    }

    private func frase(_ s: StatoScansione) -> String {
        let n = "\(Formati.numero(s.fatte)) di \(Formati.numero(s.totale))"
        return switch s.fase { case .peso: "Misuro lo spazio, \(n)"; case .sguardo: "Guardo le foto, \(n). Puoi già usare tutto."; default: "Cerco copie e scatti simili" }
    }
}

/// Le foto vere della categoria in una striscia, poi nome e peso.
private struct RigaCategoria: View {
    var categoria: Categoria
    @Environment(Libreria.self) private var libreria
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        let p = libreria.inventario[categoria]
        // Con i caratteri molto grandi nome e peso non stanno sulla stessa riga: il peso va sotto.
        let disposto = corpo.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        VStack(spacing: 0) {
            HStack(spacing: Misure.fessura) {
                ForEach(anteprime, id: \.self) { Foto(id: $0).frame(height: 88) }
                ForEach(0..<max(0, 4 - anteprime.count), id: \.self) { _ in Rectangle().fill(Color(.quaternarySystemFill)).frame(height: 88) }
            }
            HStack(alignment: corpo.isAccessibilitySize ? .center : .firstTextBaseline) {
                disposto {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(categoria.titolo).font(.headline)
                        Text(sotto(p)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if !corpo.isAccessibilitySize { Spacer() }
                    Text(Peso.testo(p.byte, esatto: p.esatto)).font(.largo(.headline)).contentTransition(.numericText())
                }
                if corpo.isAccessibilitySize { Spacer(minLength: 8) }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }.lineLimit(1).padding(.horizontal, Misure.margine).padding(.top, 10).padding(.bottom, 20)
        }.contentShape(.rect).accessibilityElement(children: .combine)
    }

    /// Per i gruppi si mostrano scatti dello stesso momento, così si vede subito che sono uguali.
    private var anteprime: [String] {
        switch categoria {
        case .copie: Array((libreria.inventario.copie.first?.voci ?? []).prefix(4))
        case .simili: Array((libreria.inventario.simili.max { $0.voci.count < $1.voci.count }?.voci ?? []).prefix(4))
        default: Array(libreria.inventario[categoria].voci.prefix(4))
        }
    }

    private func sotto(_ p: Inventario.Parte) -> String {
        let n = libreria.conta(p.voci)
        return switch categoria {
        case .copie: "\(Formati.numero(p.voci.count)) in più"
        case .simili: "\(Formati.numero(p.voci.count)) in più, \(Formati.quanti(libreria.inventario.simili.count, "gruppo", "gruppi"))"
        case .live: "\(Formati.numero(p.voci.count)), solo il movimento"
        case .proposte: "\(Formati.elementi(foto: n.foto, video: n.video)) che di solito elimini"
        default: Formati.elementi(foto: n.foto, video: n.video)
        }
    }
}
