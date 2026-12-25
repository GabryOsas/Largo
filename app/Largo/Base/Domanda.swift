import SwiftUI

/// Una domanda prima di un passo che conta, o una cosa da sapere. Sale dal fondo da un bordo all'altro: di sopra che cosa succede, di sotto le stesse lastre del resto dell'app.
/// Si risponde sempre con una lastra, che dice quello che fa; «Annulla» sta in cima, dove le pagine hanno «Chiudi».
struct Domanda: Identifiable {
    let id = UUID()
    var titolo: String
    var testo: String
    /// Vuoto quando non c'è niente da scegliere.
    var no: String?
    var risposte: [Lastra]
}

extension View {
    /// La risposta si esegue quando il foglio se n'è andato: può aprire a sua volta un'altra pagina.
    func domanda(_ titolo: String, _ testo: String, aperta: Binding<Bool>, _ risposte: Lastra?...) -> some View {
        modifier(Chiede(domanda: Domanda(titolo: titolo, testo: testo, no: "Annulla", risposte: risposte.compactMap { $0 }), aperta: aperta))
    }
    /// Una cosa da sapere e basta: un errore, un lavoro finito.
    func avviso(_ titolo: String, _ testo: String, aperto: Binding<Bool>, poi: @escaping () -> Void = {}) -> some View {
        modifier(Chiede(domanda: Domanda(titolo: titolo, testo: testo, no: nil, risposte: [Lastra("Ho capito", id: "domanda-capito", azione: poi)]), aperta: aperto))
    }
    /// Un guaio: finché c'è un testo da dire, si dice.
    func guaio(_ titolo: String, _ testo: Binding<String?>) -> some View {
        avviso(titolo, testo.wrappedValue ?? "", aperto: Binding(get: { testo.wrappedValue != nil }, set: { if !$0 { testo.wrappedValue = nil } }))
    }
    /// Una pagina piccola che sale dal fondo come le domande, alta quanto quello che contiene. Da dentro si chiude con `scendi`; `poi` parte quando se n'è andata.
    func foglio<T: Identifiable, C: View>(_ cosa: Binding<T?>, id: String, poi: @escaping () -> Void = {}, @ViewBuilder _ dentro: @escaping (T) -> C) -> some View {
        modifier(Apre(cosa: cosa, id: id, poi: poi, dentro: dentro))
    }
    func foglio<C: View>(aperto: Binding<Bool>, id: String, poi: @escaping () -> Void = {}, @ViewBuilder _ dentro: @escaping () -> C) -> some View {
        foglio(Binding<Voluta?>(get: { aperto.wrappedValue ? Voluta(id: id) : nil }, set: { if $0 == nil { aperto.wrappedValue = false } }), id: id, poi: poi) { _ in dentro() }
    }
    /// Al posto dei menu di sistema: i comandi, o le scelte, uno sotto l'altro nello stesso foglio.
    func opzioni(aperte: Binding<Bool>, _ gruppi: [Opzioni]) -> some View { modifier(ApreOpzioni(aperte: aperte, gruppi: gruppi)) }
}

/// Una cosa che si può toccare in un foglio: un comando, con scritto sotto che cosa fa, o una scelta fra tante, con la spunta su quella di adesso.
struct Opzione {
    var testo: String
    var sotto: String?
    var scelta = false
    var spenta = false
    var azione: () -> Void
    init(_ testo: String, _ sotto: String? = nil, scelta: Bool = false, spenta: Bool = false, azione: @escaping () -> Void) { self.testo = testo; self.sotto = sotto; self.scelta = scelta; self.spenta = spenta; self.azione = azione }
}

/// Quelle che vanno insieme, con il loro titolo.
struct Opzioni {
    var titolo: String?
    var voci: [Opzione]
    init(_ voci: [Opzione]) { self.voci = voci }
    init(_ titolo: String, _ voci: [Opzione]) { self.titolo = titolo; self.voci = voci }
}

/// L'opzione toccata parte quando il foglio se n'è andato: può aprire a sua volta un'altra pagina.
private struct ApreOpzioni: ViewModifier {
    @Binding var aperte: Bool
    var gruppi: [Opzioni]
    @State private var poi: (() -> Void)?
    func body(content: Content) -> some View {
        content.foglio(aperto: $aperte, id: "opzioni-chiudi", poi: { let f = poi; poi = nil; f?() }) { ElencoOpzioni(gruppi: gruppi) { poi = $0 } }
    }
}

private struct ElencoOpzioni: View {
    var gruppi: [Opzioni]
    var tocca: (@escaping () -> Void) -> Void
    @Environment(\.scendi) private var scendi

    var body: some View {
        ScrollViewReader { p in
            QuantoBasta {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(gruppi.indices, id: \.self) { i in
                        if let t = gruppi[i].titolo { Text(t).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Misure.margine).padding(.top, i == 0 ? 6 : 26).padding(.bottom, 8) }
                        Filo().padding(.horizontal, Misure.margine)
                        ForEach(gruppi[i].voci.indices, id: \.self) { j in riga(gruppi[i].voci[j]).id("\(i)-\(j)") }
                    }
                }.padding(.bottom, 12)
            }
            // In un elenco lungo si parte da quella di adesso.
            .onAppear { for i in gruppi.indices { if let j = gruppi[i].voci.firstIndex(where: \.scelta), j > 6 { p.scrollTo("\(i)-\(j)", anchor: .center) } } }
        }
    }

    private func riga(_ v: Opzione) -> some View {
        Button { tocca(v.azione); scendi() } label: {
            RigaBase(v.testo, v.sotto, alta: v.sotto == nil ? 54 : Misure.voce, dopo: { if v.scelta { Image(systemName: "checkmark").font(.body.weight(.bold)).accessibilityHidden(true) } }).opacity(v.spenta ? 0.4 : 1)
        }
        .buttonStyle(Premuta()).disabled(v.spenta).accessibilityAddTraits(v.scelta ? .isSelected : [])
    }
}

extension EnvironmentValues {
    /// Fa scendere il foglio che contiene la vista.
    @Entry var scendi: @MainActor () -> Void = {}
    /// Da che parte sta un comando della testata: una scritta corta deve toccare il margine, non il centro del suo spazio.
    @Entry var lato: Alignment = .leading
}

/// Il foglio si muove da sé: la pagina che lo contiene compare e sparisce senza animazione.
@MainActor private func subito(_ f: () -> Void) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t, f) }

private struct Apre<T: Identifiable, C: View>: ViewModifier {
    @Binding var cosa: T?
    var id: String
    var poi: () -> Void
    @ViewBuilder var dentro: (T) -> C
    @State private var mostrata: T?

    func body(content: Content) -> some View {
        content
            .onChange(of: cosa?.id, initial: true) { _, x in if x == nil { if mostrata != nil { subito { mostrata = nil } } } else if mostrata == nil { subito { mostrata = cosa } } }
            .fullScreenCover(item: $mostrata, onDismiss: poi) { t in
                Foglio(id: id, fine: { subito { mostrata = nil }; cosa = nil }) { dentro(t) }
            }
    }
}

private struct Foglio<C: View>: View {
    var id: String
    var fine: () -> Void
    @ViewBuilder var dentro: C
    @State private var via = false
    var body: some View {
        Pannello(comando: "Chiudi", id: id, via: $via, fine: fine) { dentro }.environment(\.scendi, { via = true })
    }
}

/// Fermo finché ci sta, altrimenti scorre: un foglio non è mai più alto dello schermo.
struct QuantoBasta<C: View>: View {
    @ViewBuilder var dentro: C
    var body: some View { ViewThatFits(in: .vertical) { dentro; ScrollView { dentro }.scrollBounceBehavior(.basedOnSize) } }
}

/// Quello che le domande e i fogli hanno in comune: il buio dietro, la carta che sale da un bordo all'altro, il comando per lasciar perdere in cima.
private struct Pannello<C: View>: View {
    /// Senza comando si risponde e basta: né il buio né un trascinamento lo chiudono.
    var comando: String?
    var id: String
    /// Vero quando deve scendere; arrivato in fondo chiama `fine`.
    @Binding var via: Bool
    var fine: () -> Void
    @ViewBuilder var dentro: C
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var su = false
    @State private var alto: CGFloat = 900
    /// Quanto lo si sta tirando in giù con il dito.
    @GestureState(resetTransaction: Transaction(animation: .spinta)) private var tirato: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(su ? 0.55 : 0).contentShape(.rect).onTapGesture { lascia() }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                if let comando { Comando(comando) { lascia() }.accessibilityIdentifier(id).padding(.horizontal, Misure.margine).padding(.top, 6) }
                dentro
            }
            .padding(.bottom, Misure.sotto).frame(width: Misure.larghezza).background(Color.carta)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alto = $0 }
            .offset(y: su ? tirato : fermo ? 0 : alto).opacity(su || !fermo ? 1 : 0)
            .gesture(DragGesture(minimumDistance: 12, coordinateSpace: .global).updating($tirato) { v, s, _ in if comando != nil { s = max(0, v.translation.height) } }.onEnded { v in if v.translation.height > 90 || v.predictedEndTranslation.height > 240 { lascia() } })
            .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape) { lascia() }
            .padding(.top, 96)
        }
        .ignoresSafeArea().foregroundStyle(Color.inchiostro).tint(.inchiostro)
        .presentationBackground(.clear)
        .onAppear { withAnimation(fermo ? .quieta : .spinta) { su = true } }
        .onChange(of: via) { _, si in if si { withAnimation(.quieta) { su = false } completion: { fine() } } }
    }

    private func lascia() { if comando != nil { via = true } }
}

private struct Chiede: ViewModifier {
    var domanda: Domanda
    @Binding var aperta: Bool
    /// Quella sullo schermo, com'era quando si è aperta: mentre scende non cambia sotto gli occhi.
    @State private var mostrata: Domanda?
    @State private var poi: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .onChange(of: aperta, initial: true) { _, si in if si, mostrata == nil { subito { mostrata = domanda } } }
            .fullScreenCover(item: $mostrata, onDismiss: { let f = poi; poi = nil; f?() }) { d in
                FoglioDomanda(domanda: d) { f in poi = f; aperta = false; subito { mostrata = nil } }
            }
    }
}

private struct FoglioDomanda: View {
    var domanda: Domanda
    var chiudi: ((() -> Void)?) -> Void
    @State private var via = false
    @State private var risposta: (() -> Void)?

    var body: some View {
        Pannello(comando: domanda.no, id: "domanda-annulla", via: $via, fine: { chiudi(risposta) }) {
            QuantoBasta { scritte }
            Lastre(lastra(0), lastra(1))
        }
    }

    private var scritte: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(domanda.titolo).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("domanda")
            if !domanda.testo.isEmpty { Text(domanda.testo).font(.subheadline.weight(.medium)).accessibilityIdentifier("domanda-testo") }
        }
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, domanda.no == nil ? 22 : 6).padding(.bottom, 22)
    }

    /// Una risposta sola: un secondo tocco mentre il foglio scende non conta.
    private func lastra(_ i: Int) -> Lastra? {
        guard domanda.risposte.indices.contains(i) else { return nil }
        var l = domanda.risposte[i]; let f = l.azione
        l.azione = { if !via { risposta = f; via = true } }
        return l
    }
}
