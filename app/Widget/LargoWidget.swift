import SwiftUI
import UIKit
import WidgetKit

@main struct Raccolta: WidgetBundle { var body: some Widget { GiornoWidget() } }

struct Momento: TimelineEntry { var date: Date; var giorno: DatiWidget.Giorno?; var serie = 0; var fatto = false; var immagine: UIImage? }

struct Fornitore: TimelineProvider {
    func placeholder(in context: Context) -> Momento { Momento(date: .now, giorno: DatiWidget.Giorno(data: .now, quante: 12, anni: 3, anno: 2023), serie: 4) }
    func getSnapshot(in context: Context, completion: @escaping (Momento) -> Void) { completion(momenti().first ?? placeholder(in: context)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Momento>) -> Void) { let m = momenti(); completion(Timeline(entries: m.isEmpty ? [Momento(date: .now)] : m, policy: .atEnd)) }

    /// Un momento per ogni giorno preparato dall'app, da oggi in poi.
    private func momenti() -> [Momento] {
        guard let d = DatiWidget.leggi() else { return [] }
        let c = Calendar.current, oggi = c.startOfDay(for: .now)
        return d.giorni.filter { $0.data >= oggi }.map { g in
            let i = g.foto.flatMap { DatiWidget.cartella?.appendingPathComponent($0) }.flatMap { UIImage(contentsOfFile: $0.path) }
            return Momento(date: max(g.data, .now), giorno: g, serie: d.serie, fatto: d.fattoIl.map { c.isDate($0, inSameDayAs: g.data) } ?? false, immagine: i)
        }
    }
}

struct GiornoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "giorno", provider: Fornitore()) { m in Faccia(m: m).widgetURL(URL(string: "largo://giorno")) }
            .configurationDisplayName("In questo giorno").description("Una foto scattata oggi in un altro anno e la tua serie.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
            .contentMarginsDisabled()
    }
}

/// Una foto di oggi in un altro anno e la parola che riempie la sua lastra.
private struct Faccia: View {
    var m: Momento
    @Environment(\.widgetFamily) private var forma

    var body: some View {
        switch forma {
        case .accessoryInline: Text(riga)
        case .accessoryCircular: ZStack { AccessoryWidgetBackground(); VStack(spacing: 1) { Parola("\(m.serie)").frame(width: 30, height: 20); Text(m.serie == 1 ? "giorno" : "giorni").font(.system(size: 10, weight: .semibold)) } }.containerBackground(.clear, for: .widget).accessibilityElement(children: .ignore).accessibilityLabel("Serie di \(m.serie) giorni")
        case .accessoryRectangular: VStack(alignment: .leading, spacing: 4) { Parola(parola).frame(height: 20); Text(riga).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading).containerBackground(.clear, for: .widget).accessibilityElement(children: .ignore).accessibilityLabel("In questo giorno, \(riga)")
        default: riquadro.containerBackground(Color.carta, for: .widget).accessibilityElement(children: .ignore).accessibilityLabel("In questo giorno, \(riga)")
        }
    }

    private var vuoto: Bool { m.fatto || (m.giorno?.quante ?? 0) == 0 || m.immagine == nil }
    private var parola: String { m.fatto ? "Fatto" : vuoto ? "Oggi" : m.giorno?.anno.map(String.init) ?? "Oggi" }

    private var riga: String {
        if m.fatto { return m.serie > 1 ? "\(m.serie) giorni di fila" : "Per oggi basta così" }
        guard let g = m.giorno, g.quante > 0 else { return "Niente da rivedere" }
        return "\(g.quante) foto, \(g.anni == 1 ? "un anno" : "\(g.anni) anni")"
    }

    /// Come nell'app: la foto, e sotto una lastra d'inchiostro da un bordo all'altro con la parola che la riempie. Quando non c'è niente da vedere la parola si prende tutto.
    @ViewBuilder private var riquadro: some View {
        GeometryReader { g in
            let aria: CGFloat = 16, larga = max(1, g.size.width - aria * 2)
            if vuoto {
                VStack(alignment: .leading, spacing: 8) { Parola(parola).fill(Color.inchiostro).frame(width: larga, height: max(20, g.size.height - 60)); Text(riga).font(.footnote.weight(.semibold)).foregroundStyle(Color.inchiostro).lineLimit(1).minimumScaleFactor(0.75) }.padding(aria)
            } else {
                let alta: CGFloat = forma == .systemLarge ? 48 : 26
                VStack(spacing: 0) {
                    foto
                    VStack(alignment: .leading, spacing: 6) { Parola(parola).fill(Color.sullaLastra).frame(width: larga, height: alta); Text(riga).font(.footnote.weight(.semibold)).foregroundStyle(Color.sullaLastra).lineLimit(1).minimumScaleFactor(0.75) }
                        .padding(.horizontal, aria).padding(.top, 12).padding(.bottom, 12).frame(maxWidth: .infinity, alignment: .leading).background(Color.lastra)
                }
            }
        }
    }

    private var foto: some View { Color.clear.overlay { if let i = m.immagine { Image(uiImage: i).resizable().scaledToFill() } }.clipped() }
}
