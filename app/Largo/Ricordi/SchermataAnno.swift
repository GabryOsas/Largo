import CoreLocation
import SwiftUI
import Nucleo

/// L'anno in pagine da sfogliare: una cifra, una frase, una tua foto.
struct SchermataAnno: View {
    var anno: Int
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var a: Annata?
    @State private var giorno: [String] = []
    @State private var posto: String?
    @State private var cartolina: Image?
    @State private var pagina = 0

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let a { pagine(a) } else { ProgressView().tint(.white) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { if let cartolina { ShareLink(item: cartolina, preview: SharePreview("Il mio \(String(anno))", image: cartolina)) { Label("Condividi", systemImage: "square.and.arrow.up") } } }
                ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.tint(.primary) }
            }
        }
        .environment(\.colorScheme, .dark).tint(.white)
        .task { await calcola() }
    }

    private func calcola() async {
        let v = libreria.voci, an = libreria.archivio.analisi, c = libreria.calendario, y = anno
        let r = await Task.detached(priority: .userInitiated) { () -> (Annata?, [String]) in
            let a = Annata(anno: y, voci: v, analisi: an, calendario: c)
            let g = a?.giornoPieno.map { p in v.filter { $0.data.map { c.isDate($0, inSameDayAs: p.data) } ?? false } } ?? []
            return (a, Montaggio.scegli(g, an, quante: 1))
        }.value
        a = r.0; giorno = r.1
        guard let a else { return }
        if let l = a.luogoPrincipale { posto = await Posti.nome(CLLocation(latitude: l.latitudine, longitude: l.longitudine)) }
        var foto: [UIImage] = []
        for id in a.migliori { if let x = libreria.asset[id], let i = try? await Immagini.intera(x, lato: 900) { foto.append(i) } }
        let r2 = ImageRenderer(content: Cartolina(a: a, foto: foto)); r2.scale = 1
        if let i = r2.uiImage { cartolina = Image(uiImage: i) }
    }

    private func pagine(_ a: Annata) -> some View {
        let m = a.migliori
        func f(_ i: Int) -> String? { m.isEmpty ? libreria.voci.first { $0.data.map { libreria.calendario.component(.year, from: $0) == anno } ?? false }?.id : m[i % m.count] }
        return TabView(selection: $pagina) {
            Pagina(foto: f(0)) { Text("Il tuo anno").font(.title3.weight(.semibold)); cifra(String(anno), 110) }.tag(0)
            Pagina(foto: f(1)) {
                cifra(Formati.numero(a.foto), 88); Text("foto").font(.largo(.title2))
                if a.video > 0 { frase("E \(Formati.numero(a.video)) video, \(tempo(a.secondiVideo)) in tutto.") }
                frase("Occupano \(Formati.byte(a.byte)).")
            }.tag(1)
            if let t = a.meseTop {
                Pagina(foto: libreria.fasce.first { $0.mese == Mese(anno: anno, mese: t) }?.copertina ?? f(2)) {
                    cifra(Formati.mese(t), 60); frase("Il mese in cui hai fotografato di più.")
                    Barre(valori: a.mesi, nomi: Formati.mesi.map { String($0.prefix(1)) }, forte: t - 1).frame(height: 130).padding(.top, 18)
                }.tag(2)
            }
            if let g = a.giornoPieno { Pagina(foto: giorno.first ?? f(3)) { cifra(g.data.giornoMese, 56); frase("Il giorno più pieno: \(Formati.numero(g.quante)) scatti."); if a.serieGiorni > 2 { frase("E una volta hai fotografato per \(a.serieGiorni) giorni di fila.") } }.tag(3) }
            if let o = a.oraTop { Pagina(foto: f(4)) { cifra(o == 0 ? "Mezzanotte" : o == 1 ? "L'una" : "Le \(o)", 88); frase("L'ora in cui scatti di più."); Barre(valori: a.ore, nomi: (0..<24).map { $0 % 6 == 0 ? "\($0)" : "" }, forte: o).frame(height: 130).padding(.top, 18) }.tag(4) }
            if a.luoghi > 0 { Pagina(foto: f(5)) { cifra(Formati.numero(a.luoghi), 110); Text(a.luoghi == 1 ? "zona" : "zone diverse").font(.largo(.title2)); if let posto { frase("Soprattutto \(posto).") } }.tag(5) }
            if m.count >= 9 {
                VStack(alignment: .leading, spacing: 18) {
                    Spacer()
                    Text("Le tue nove").font(.largo(40, .heavy)).padding(.horizontal, 24)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Misure.fessura), count: 3), spacing: Misure.fessura) { ForEach(m.prefix(9), id: \.self) { Foto(id: $0).aspectRatio(1, contentMode: .fit) } }
                    Spacer()
                }.foregroundStyle(.white).padding(.bottom, 40).tag(6)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always)).ignoresSafeArea()
    }

    private func cifra(_ t: String, _ c: CGFloat) -> some View { Text(t).font(.largo(c, .black)).lineLimit(1).minimumScaleFactor(0.4) }
    private func frase(_ t: String) -> some View { Text(t).font(.title3.weight(.medium)).fixedSize(horizontal: false, vertical: true) }
    private func tempo(_ s: Double) -> String {
        let m = Int(s / 60)
        if m < 1 { return "\(Int(s)) secondi" }
        return m < 60 ? Formati.quanti(m, "minuto", "minuti") : Formati.quanti(m / 60, "ora", "ore") + (m % 60 > 0 ? " e \(Formati.quanti(m % 60, "minuto", "minuti"))" : "")
    }
}

private struct Pagina<C: View>: View {
    var foto: String?
    @ViewBuilder var testo: C
    var body: some View {
        Foto(id: foto).overlay { Color.black.opacity(0.18) }.overlay { Velo(forza: 0.8) }.ignoresSafeArea()
            .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 4) { testo }.sopraFoto().padding(.horizontal, 24).padding(.bottom, 64).frame(maxWidth: .infinity, alignment: .leading) }
            .accessibilityElement(children: .combine)
    }
}

private struct Barre: View {
    var valori: [Int], nomi: [String], forte: Int
    var body: some View {
        let m = max(1, valori.max() ?? 1)
        HStack(alignment: .bottom, spacing: valori.count > 12 ? 3 : 6) {
            ForEach(valori.indices, id: \.self) { i in
                VStack(spacing: 6) {
                    GeometryReader { g in RoundedRectangle(cornerRadius: 3).fill(.white.opacity(i == forte ? 1 : 0.4)).frame(height: max(3, g.size.height * CGFloat(valori[i]) / CGFloat(m))).frame(maxHeight: .infinity, alignment: .bottom) }
                    Text(nomi[i]).font(.caption2.weight(.semibold)).opacity(i == forte ? 1 : 0.7).fixedSize().frame(height: 12)
                }.frame(maxWidth: .infinity)
            }
        }.accessibilityHidden(true)
    }
}

/// L'immagine da condividere: nove foto e due numeri.
private struct Cartolina: View {
    var a: Annata
    var foto: [UIImage]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(a.anno)).font(.system(size: 230, weight: .black).width(.expanded)).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 60).padding(.top, 150)
            if foto.count >= 9 {
                VStack(spacing: 6) { ForEach(0..<3, id: \.self) { r in HStack(spacing: 6) { ForEach(0..<3, id: \.self) { c in Image(uiImage: foto[r * 3 + c]).resizable().scaledToFill().frame(width: 356, height: 356).clipped() } } } }.padding(.top, 50)
            } else if let f = foto.first { Image(uiImage: f).resizable().scaledToFill().frame(width: 1080, height: 1080).clipped().padding(.top, 50) }
            HStack(alignment: .firstTextBaseline, spacing: 70) {
                numero(Formati.numero(a.foto), "foto"); if a.video > 0 { numero(Formati.numero(a.video), "video") }; if a.luoghi > 0 { numero(Formati.numero(a.luoghi), a.luoghi == 1 ? "zona" : "zone") }
            }.padding(.horizontal, 60).padding(.top, 60)
            Spacer(minLength: 0)
        }.foregroundStyle(.white).frame(width: 1080, height: 1920, alignment: .topLeading).background(.black)
    }
    private func numero(_ n: String, _ t: String) -> some View { VStack(alignment: .leading, spacing: 0) { Text(n).font(.system(size: 78, weight: .heavy).width(.expanded)); Text(t).font(.system(size: 40, weight: .medium)).opacity(0.7) } }
}
