import Photos
import UIKit
import UserNotifications
import WidgetKit
import Nucleo

/// Prepara i prossimi sette giorni: le notifiche, se le hai chieste, e le foto per il widget.
@MainActor enum Promemoria {
    static func chiedi() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false }

    private static var lavoro: Task<Void, Never>?

    static func aggiorna(_ l: Libreria) async {
        guard l.pronta else { return }
        lavoro?.cancel()
        let t = Task {
            // Più cambiamenti di fila diventano un aggiornamento solo.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await scrivi(l)
        }
        lavoro = t
        await t.value
    }

    private static func scrivi(_ l: Libreria) async {
        let prefs = Preferenze.condivise, c = l.calendario, voci = l.voci, analisi = l.archivio.analisi, oggi = c.startOfDay(for: Date())
        let giorni = await Task.detached(priority: .utility) {
            (0..<7).map { k -> (Date, [Voce], Int, String?) in
                let g = c.date(byAdding: .day, value: k, to: oggi)!
                let r = Raccolte.inQuestoGiorno(voci, oggi: g, calendario: c), v = r.flatMap(\.voci)
                return (g, v, r.count, Raccolte.copertina(v, analisi))
            }
        }.value
        guard !Task.isCancelled else { return }

        var avvisi: [UNNotificationRequest] = []
        if prefs.promemoria {
            for (k, g) in giorni.enumerated() where !g.1.isEmpty && !(k == 0 && l.giornoFatto) {
                let quando = g.0.addingTimeInterval(Double(prefs.oraPromemoria) * 60)
                guard quando > Date() else { continue }
                let x = UNMutableNotificationContent()
                x.title = g.0.giornoMese
                let anni = Set(g.1.compactMap { $0.data.map { c.component(.year, from: $0) } }).sorted()
                x.body = "\(Formati.numero(g.1.count)) foto " + (anni.count == 1 ? "del \(anni[0])" : "dal \(anni[0]) al \(anni.last!)")
                x.sound = .default
                x.userInfo = ["apri": "giorno"]
                avvisi.append(UNNotificationRequest(identifier: "giorno-\(k)", content: x, trigger: UNCalendarNotificationTrigger(dateMatching: c.dateComponents([.year, .month, .day, .hour, .minute], from: quando), repeats: false)))
            }
        }
        // Togliere gli avvisi vecchi aspetta la risposta di iOS: mai sul filo dell'interfaccia.
        let nuovi = avvisi
        await Task.detached(priority: .utility) {
            let centro = UNUserNotificationCenter.current()
            centro.removePendingNotificationRequests(withIdentifiers: (0..<7).map { "giorno-\($0)" })
            for a in nuovi { try? await centro.add(a) }
        }.value

        guard let cartella = DatiWidget.cartella else { return }
        var d = DatiWidget()
        d.serie = l.serieAttuale; d.fattoIl = prefs.serie.ultimo
        for (k, g) in giorni.enumerated() {
            var x = DatiWidget.Giorno(data: g.0, quante: g.1.count, anni: g.2)
            if let id = g.3, let a = l.asset[id] {
                let nome = "giorno-\(k).jpg", u = cartella.appendingPathComponent(nome)
                let fatto = await Task.detached(priority: .utility) { () -> Bool in
                    guard let i = await Archivista.miniatura(a, lato: 900), let j = UIImage(cgImage: i).jpegData(compressionQuality: 0.8) else { return false }
                    return (try? j.write(to: u, options: .atomic)) != nil
                }.value
                if fatto { x.foto = nome; x.anno = g.1.first { $0.id == id }?.data.map { c.component(.year, from: $0) } }
            }
            d.giorni.append(x)
        }
        guard !Task.isCancelled else { return }
        d.scrivi()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Toccando la notifica si apre direttamente il mazzo di oggi.
final class Notifiche: NSObject, UNUserNotificationCenterDelegate {
    static let condivise = Notifiche()
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.notification.request.content.userInfo["apri"] as? String == "giorno", let u = URL(string: "largo://giorno") else { return }
        await MainActor.run { UIApplication.shared.open(u) }
    }
}
