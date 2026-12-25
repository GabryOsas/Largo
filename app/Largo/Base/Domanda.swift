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

    /// Il foglio si muove da sé: la pagina che lo contiene compare e sparisce senza animazione.
    private func subito(_ f: () -> Void) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t, f) }
}

private struct FoglioDomanda: View {
    var domanda: Domanda
    var chiudi: ((() -> Void)?) -> Void
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var su = false
    @State private var alto: CGFloat = 900
    @State private var risposto = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(su ? 0.55 : 0).contentShape(.rect).onTapGesture { if domanda.no != nil { rispondi(nil) } }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                if let no = domanda.no { Comando(no) { rispondi(nil) }.accessibilityIdentifier("domanda-annulla").padding(.horizontal, Misure.margine).padding(.top, 6) }
                ViewThatFits(in: .vertical) { scritte; ScrollView { scritte }.scrollBounceBehavior(.basedOnSize) }
                Lastre(lastra(0), lastra(1))
            }
            .padding(.bottom, Misure.sotto).frame(width: Misure.larghezza).background(Color.carta)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alto = $0 }
            .offset(y: su || fermo ? 0 : alto).opacity(su || !fermo ? 1 : 0)
            .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape) { rispondi(nil) }
        }
        .ignoresSafeArea().foregroundStyle(Color.inchiostro).tint(.inchiostro)
        .presentationBackground(.clear)
        .onAppear { withAnimation(fermo ? .quieta : .spinta) { su = true } }
    }

    private var scritte: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(domanda.titolo).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("domanda")
            if !domanda.testo.isEmpty { Text(domanda.testo).font(.subheadline.weight(.medium)).accessibilityIdentifier("domanda-testo") }
        }
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, domanda.no == nil ? 22 : 6).padding(.bottom, 22)
    }

    private func lastra(_ i: Int) -> Lastra? {
        guard domanda.risposte.indices.contains(i) else { return nil }
        var l = domanda.risposte[i]; let f = l.azione
        l.azione = { rispondi(f) }
        return l
    }

    /// Una risposta sola: un secondo tocco mentre il foglio scende non conta.
    private func rispondi(_ f: (() -> Void)?) {
        guard !risposto else { return }
        risposto = true
        withAnimation(.quieta) { su = false } completion: { chiudi(f) }
    }
}
