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

private struct Faccia: View {
    var m: Momento
    @Environment(\.widgetFamily) private var forma

    var body: some View {
        switch forma {
        case .accessoryInline: Text(riga)
        case .accessoryCircular: ZStack { AccessoryWidgetBackground(); VStack(spacing: 0) { Image(systemName: m.fatto ? "checkmark" : "flame.fill").font(.footnote); Text("\(m.serie)").font(.system(.title3, weight: .bold).width(.expanded)) } }.containerBackground(.clear, for: .widget)
        case .accessoryRectangular: VStack(alignment: .leading) { Text("In questo giorno").font(.headline); Text(riga) }.frame(maxWidth: .infinity, alignment: .leading).containerBackground(.clear, for: .widget)
        default: foto
        }
    }

    private var riga: String {
        if m.fatto { return "Fatto per oggi" }
        guard let g = m.giorno, g.quante > 0 else { return "Oggi niente da rivedere" }
        return "\(g.quante) foto, \(g.anni == 1 ? "un anno" : "\(g.anni) anni")"
    }

    private var foto: some View {
        let grande = forma != .systemSmall
        return VStack(alignment: .leading, spacing: 1) {
            HStack {
                Spacer()
                if m.serie > 0 { HStack(spacing: 3) { Image(systemName: "flame.fill"); Text("\(m.serie)").monospacedDigit() }.font(.system(.subheadline, weight: .bold).width(.expanded)) }
            }
            Spacer()
            Text(m.giorno?.anno.map(String.init) ?? "Largo").font(.system(size: grande ? 34 : 26, weight: .heavy).width(.expanded))
            Text(riga).font(grande ? .subheadline : .footnote)
        }
        .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 5, y: 1).padding(16)
        .containerBackground(for: .widget) {
            if let i = m.immagine {
                ZStack { Color.black; Image(uiImage: i).resizable().scaledToFill(); LinearGradient(colors: [.black.opacity(0.12), .clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom) }
            } else { Color(white: 0.12) }
        }
    }
}
