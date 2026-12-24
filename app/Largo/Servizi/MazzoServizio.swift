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
                    GeometryReader { g in
                        nastroVista(g.size).frame(width: g.size.width, height: g.size.height).contentShape(.rect).gesture(gesto(g.size))
                            .onAppear { spazio = g.size }.onChange(of: g.size) { spazio = g.size }
                    }.clipped().padding(.top, 8)
                    HStack(spacing: 8) {
                        Comando("Annulla", azione: annulla).disabled(indice == 0).accessibilityIdentifier("annulla")
                        Spacer(minLength: 0)
                        Comando("Dopo") { esegui(.dopo) }.accessibilityIdentifier("dopo")
                        Spacer(minLength: 0)
                        Comando("Guarda", lato: .trailing) { dentro = ora }.accessibilityHint("Mostra che cosa c'è dentro")
                    }.padding(.horizontal, Misure.margine).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    Bilancia(nastro: nastro, via: "Cestina", elimina: { esegui(.elimina) }, tieni: { esegui(.tieni) })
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
        return ZStack {
            Text("\(Formati.numero(min(indice + 1, max(1, fila.count)))) di \(Formati.numero(fila.count))").font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText()).accessibilityIdentifier("contatore")
            HStack {
                Comando("Chiudi") { chiudi() }.accessibilityIdentifier("chiudi")
                Spacer(minLength: 0)
                DaRivedere(quante: n, fine: "da cestinare") { rivede = true }
            }
        }.padding(.horizontal, Misure.margine).frame(height: Misure.testata).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func nastroVista(_ s: CGSize) -> some View {
        let vicini = (max(0, indice - 1)..<min(fila.count, indice + 2)).map { ($0, fila[$0]) }, v = nastro.accanto(indice + 1 < fila.count ? fila[indice + 1].id : nil, s)
        return ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(vicini, id: \.1.id) { i, m in
                Foglio(mucchio: m).frame(width: s.width, height: s.height)
                    .offset(i == indice ? CGSize(width: nastro.x.x, height: nastro.y.x) : v?.dove ?? .zero)
                    .opacity(i == indice || m.id == v?.vicina ? 1 : 0).allowsHitTesting(false).accessibilityHidden(i != indice)
            }
            if let v {
                let colore = v.scelta == .elimina ? Color.via : .inchiostro
                if nastro.asse == .lato {
                    Varco(testo: v.scelta == .elimina ? "Cestina" : "Tieni", colore: colore, aperto: v.aperto, alto: s.height).offset(x: v.lato > 0 ? s.width + nastro.x.x : nastro.x.x - v.aperto)
                } else {
                    let m = min(9, v.aperto * 0.1)
                    Parola("Dopo", tira: 9).fill(colore).frame(width: Misure.piena, height: max(0, v.aperto - m * 2)).offset(x: Misure.margine, y: v.lato > 0 ? s.height + nastro.y.x + m : nastro.y.x - v.aperto + m).accessibilityHidden(true)
                }
            }
        }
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
        let finito = ora == nil, da = ora?.id
        // Di solito è quella subito prima; se nel frattempo il riepilogo ha cambiato altro, si torna comunque su quella giusta.
        guard let i = fila.firstIndex(where: { $0.id == u.id }) else { return }
        withAnimation(finito ? movimento : nil) { indice = min(indice, i) }
        guard !finito, let da else { nastro.riparti(); return }
        nastro.indietro(da, u.era, spazio, fermo: fermo)
    }
}

/// Un mittente o un file, grande come una foto: chi è, quanto pesa, che cosa manda.
private struct Foglio: View {
    var mucchio: Mucchio
    @Environment(\.dynamicTypeSize) private var corpo

    var body: some View {
        GeometryReader { g in
            // Senza esempi da mostrare il nome prende il posto che c'è.
            let solo = mucchio.esempi.isEmpty, alta = min(g.size.height * 0.36, 190), righe = Lettere.spezza(mucchio.titolo, in: CGSize(width: Misure.piena, height: alta))
            VStack(alignment: .leading, spacing: 0) {
                // Un nome corto resta basso e largo: non si gonfia per riempire lo spazio.
                Parola(righe: righe).fill(Color.sullaLastraDue).frame(width: Misure.piena, height: solo ? max(alta, min(g.size.height * 0.7, Lettere.massima(righe, larga: Misure.piena))) : min(alta, CGFloat(righe.count) * 84)).accessibilityHidden(true)
                Text(mucchio.peso.iniziale).font(.title2.weight(.bold)).padding(.top, 18)
                Text(mucchio.sotto()).font(.body.weight(.medium))
                if !mucchio.esempi.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(mucchio.esempi.prefix(corpo.isAccessibilitySize ? 2 : 4), id: \.self) { e in
                            Rectangle().fill(Color.sullaLastraDue.opacity(0.35)).frame(height: 1)
                            Text(e).font(.body).lineLimit(corpo.isAccessibilitySize ? 2 : 1).padding(.vertical, 11)
                        }
                    }.padding(.top, 22)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.sullaLastraDue).padding(Misure.margine).padding(.top, 6).frame(width: g.size.width, height: g.size.height, alignment: .topLeading).background(Color.lastraDue).clipped()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(mucchio.titolo), \(mucchio.sotto()), \(mucchio.peso)").accessibilityIdentifier("foglio")
    }
}
