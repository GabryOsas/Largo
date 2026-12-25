import SwiftUI
import Nucleo

/// Posta e file si scorrono come le foto: a sinistra nel cestino, a destra si tiene, in su più tardi. È lo stesso nastro del mazzo.
struct MazzoServizio: View {
    var stanza: Stanza
    @Environment(\.dismiss) private var chiudi
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var nastro = Nastro()
    @State private var fila: [Mucchio] = []
    @State private var indice = 0
    @State private var spazio = CGSize(width: 1, height: 1)
    @State private var preso = false
    @State private var oltre: Scelta?
    @State private var rivede = false
    @State private var dentro: Mucchio?

    private var ora: Mucchio? { indice < fila.count ? fila[indice] : nil }
    private var movimento: Animation { fermo ? .quieta : .spinta }

    var body: some View {
        ZStack {
            if !fila.isEmpty, ora == nil {
                RiepilogoServizio(stanza: stanza, indietro: annulla) { chiudi() }.transition(fermo ? .opacity : .move(edge: .trailing))
            } else {
                VStack(spacing: 0) {
                    testa
                    Titolo(stanza.servizio.nome, alta: Misure.mazzo)
                    GeometryReader { g in
                        carte(g.size).frame(width: g.size.width, height: g.size.height).contentShape(.rect).gesture(gesto(g.size))
                            .onAppear { spazio = g.size }.onChange(of: g.size) { spazio = g.size }
                    }.zIndex(1)
                    Fila {
                        Button(action: annulla) { VoceFila(testo: "Indietro", simbolo: "arrow.uturn.backward") }.disabled(indice == 0).accessibilityIdentifier("annulla")
                        Button { esegui(.dopo) } label: { VoceFila(testo: "Decidi dopo", accesa: nastro.versoDopo) }.accessibilityIdentifier("dopo")
                        Button { dentro = ora } label: { VoceFila(testo: "Guarda") }.accessibilityLabel("Guarda che cosa c'è dentro")
                    }.buttonStyle(Premuta())
                    lastre.zIndex(2)
                }.transition(fermo ? .opacity : .move(edge: .leading))
            }
        }
        .animation(movimento, value: ora == nil)
        .foregroundStyle(Color.inchiostro).tint(.inchiostro).background(Color.carta.ignoresSafeArea())
        .interactiveDismissDisabled()
        .onAppear { Vibra.prepara(); if fila.isEmpty { fila = stanza.scrutinio.daVedere } }
        .fullScreenCover(isPresented: $rivede) { RiepilogoServizio(stanza: stanza) }
        .sheet(item: $dentro) { DentroMucchio(mucchio: $0, servizio: stanza.servizio).presentationDetents([.medium, .large]) }
    }

    private var testa: some View {
        // Si contano le mail e i file, non i mittenti: è lo stesso numero che si legge sul comando in fondo al riepilogo.
        let n = stanza.scrutinio.scelti.reduce(0) { $0 + $1.quanti }
        return TrePosti {
            Comando("Chiudi") { chiudi() }.accessibilityIdentifier("chiudi")
            Text("\(Formati.numero(min(indice + 1, max(1, fila.count)))) di \(Formati.numero(fila.count))").font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText()).accessibilityIdentifier("contatore")
            HStack { DaRivedere(quante: n, fine: "da cestinare") { rivede = true } }
        }.padding(.horizontal, Misure.margine).frame(height: Misure.testata).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func carte(_ s: CGSize) -> some View {
        let vicini = (max(0, indice - 2)..<min(fila.count, indice + 3)).map { ($0 - indice, fila[$0]) }
        let forma = max(1, s.width - Misure.margine * 2) / max(1, s.height - Posto.cima - 10), quali = Dictionary(vicini.map { ($0.1.id, $0.1) }, uniquingKeysWith: { a, _ in a })
        return Pila(posti: vicini.map { Posto($0.1.id, $0.0, forma: forma, larga: s.width, alta: s.height) }, nastro: nastro, spazio: s) { p in
            if let m = quali[p.id] { Foglio(mucchio: m, larga: p.misura.width) }
        }
    }

    private var lastre: some View {
        let s = stanza.servizio, q = ora.map { s.quanti($0.quanti) } ?? ""
        return Bilancia(nastro: nastro, via: Lastra("Cestina", sotto: q, .rossa, id: "elimina") { esegui(.elimina) }, resta: Lastra("Tieni", sotto: s == .posta ? "restano lì" : "resta dov'è", id: "tieni") { esegui(.tieni) })
    }

    private func gesto(_ s: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if !preso { preso = true; nastro.prendi() }
                nastro.segui(v.translation, s)
                let o = nastro.lascia(.zero, s)
                if o != oltre { oltre = o; if o != nil { Vibra.soglia() } }
            }
            .onEnded { v in
                preso = false; oltre = nil
                guard let o = nastro.lascia(v.velocity, s) else { nastro.torna(v.velocity, fermo: fermo); return }
                esegui(o, v.velocity)
            }
    }

    private func esegui(_ s: Scelta, _ v: CGSize = .zero) {
        guard let m = ora else { return }
        s == .elimina ? Vibra.elimina() : Vibra.tieni()
        stanza.decidi(m.id, s); indice += 1
        nastro.avanza(m.id, s, v, spazio, fermo: fermo)
    }

    private func annulla() {
        guard indice > 0, let u = stanza.annulla() else { return }
        Vibra.tieni()
        let finito = ora == nil
        // Di solito è quella subito prima; se nel frattempo il riepilogo ha cambiato altro, si torna comunque su quella giusta.
        guard let i = fila.firstIndex(where: { $0.id == u.id }) else { return }
        withAnimation(finito ? movimento : nil) { indice = min(indice, i) }
        guard !finito else { nastro.riparti(); return }
        nastro.indietro(u.id, u.era, spazio, fermo: fermo)
    }
}

/// Un mittente o un file, grande come una foto: quanto pesa, chi è, che cosa manda.
private struct Foglio: View {
    var mucchio: Mucchio
    var larga: CGFloat
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Piena(Formati.byte(mucchio.byte), alta: 50, entro: max(1, larga - 40), colore: .sullaLastraDue)
            Text(mucchio.titolo).font(.title2.weight(.bold)).lineLimit(3).minimumScaleFactor(0.8).padding(.top, 20)
            Text(mucchio.sotto() + (mucchio.esatto ? "" : ", peso stimato")).font(.subheadline.weight(.semibold)).padding(.top, 5)
            if !mucchio.esempi.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(mucchio.esempi.prefix(corpo.isAccessibilitySize ? 2 : 4), id: \.self) { e in
                        Filo()
                        Text(e).font(.body).lineLimit(2).padding(.vertical, 12)
                    }
                }.padding(.top, 22)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.sullaLastraDue).padding(20).padding(.top, 4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.lastraDue)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(mucchio.titolo), \(mucchio.sotto()), \(mucchio.peso)").accessibilityIdentifier("foglio")
    }
}
