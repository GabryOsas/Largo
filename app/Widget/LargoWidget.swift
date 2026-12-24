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

/// La stessa riga dell'app: la parola accanto alla foto che la stringe. A giorno finito la foto se ne va e la parola si prende tutto.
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

    private var scritte: some View {
        VStack(alignment: .leading, spacing: 7) { Parola(parola).fill(Color.inchiostro).frame(height: 30); Text(riga).font(.footnote.weight(.semibold)).foregroundStyle(Color.inchiostro).lineLimit(1).minimumScaleFactor(0.75) }
    }

    @ViewBuilder private var riquadro: some View {
        if vuoto {
            GeometryReader { g in
                VStack(alignment: .leading, spacing: 8) { Parola(parola).fill(Color.inchiostro).frame(height: max(20, g.size.height - 60)); Text(riga).font(.footnote.weight(.semibold)).foregroundStyle(Color.inchiostro).lineLimit(1).minimumScaleFactor(0.75) }.padding(16)
            }
        } else if forma == .systemMedium {
            GeometryReader { g in
                HStack(spacing: 0) { scritte.padding(16).frame(width: g.size.width * 0.46, height: g.size.height, alignment: .bottom); foto.frame(width: g.size.width * 0.54, height: g.size.height).clipped() }
            }
        } else {
            VStack(spacing: 0) { foto; scritte.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 14) }
        }
    }

    private var foto: some View { Color.clear.overlay { if let i = m.immagine { Image(uiImage: i).resizable().scaledToFill() } }.clipped() }
}
