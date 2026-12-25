import SwiftUI
import UserNotifications
import Nucleo

struct SchermataImpostazioni: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Preferenze.self) private var prefs
    @Environment(\.dismiss) private var esci
    @Environment(\.openURL) private var apri
    @State private var azzera = false
    @State private var negate = false

    var body: some View {
        @Bindable var prefs = prefs
        List {
            Titolo("Impostazioni").voceTitolo()
            Group {
                TitoloSezione("Scatti simili").padding(.top, -12).voceTitolo()
                Toggle("Raggruppa gli scatti simili", isOn: $prefs.raggruppaSimili).voceElenco()
                scelta("Quanto devono somigliarsi", $prefs.severita, [(.prudente, "Quasi identici"), (.equilibrata, "Equilibrato"), (.ampia, "Stessa scena")]).onChange(of: prefs.severita) { libreria.rifaiGruppi() }
            }
            Group {
                TitoloSezione("Mentre scorri").voceTitolo()
                scelta("Avanza da solo", $prefs.avanzamento, [(0, "No")] + [2, 3, 5, 8].map { ($0, "Dopo \($0) secondi") })
                if prefs.avanzamento > 0 { Text("Se non tocchi niente la foto viene tenuta e si passa alla successiva.").didascalia().fixedSize(horizontal: false, vertical: true).voceElenco() }
                Toggle("Vibrazione", isOn: $prefs.vibrazione).voceElenco()
                Toggle("Video senza audio", isOn: $prefs.videoMuti).voceElenco()
            }
            Group {
                TitoloSezione("In questo giorno").voceTitolo()
                Toggle("Ricordami le foto di oggi", isOn: $prefs.promemoria).voceElenco()
                if prefs.promemoria { scelta("A che ora", $prefs.oraPromemoria, orari) }
            }
            Group { TitoloSezione("Aspetto").voceTitolo(); scelta("Chiaro o scuro", $prefs.tema, [(.sistema, "Automatico"), (.chiaro, "Chiaro"), (.scuro, "Scuro")]) }
            // Finché non hai guardato niente non c'è niente da contare.
            if prefs.totali.viste > 0 { Group {
                TitoloSezione("Finora").voceTitolo()
                LabeledContent("Spazio recuperato") { Text(Formati.byte(prefs.totali.liberati)).fontWeight(.semibold) }.voceElenco()
                LabeledContent("Foto e video eliminati") { Text("\(Formati.numero(prefs.totali.foto + prefs.totali.video)) su \(Formati.numero(prefs.totali.viste)) visti").fontWeight(.semibold) }.voceElenco()
                LabeledContent("Serie più lunga") { Text(Formati.quanti(prefs.serie.record, "giorno", "giorni")).fontWeight(.semibold) }.voceElenco()
            } }
            Group {
                TitoloSezione("Ricomincia", "I mesi tornano da rivedere e Largo dimentica che cosa elimini di solito. Le foto non si toccano.").voceTitolo()
                Tasto("Dimentica tutte le scelte") { azzera = true }.voceElenco(false)
                    .domanda("Dimenticare tutte le scelte?", "I mesi tornano da rivedere. Anche le foto segnate da eliminare tornano normali.", aperta: $azzera, Lastra("Dimentica") { libreria.ricominciaDaCapo(); Stanza.dimenticaTenuti() })
                Text("Le tue foto non lasciano mai l'iPhone. Largo usa la rete per scaricare i tuoi originali da iCloud e, se li colleghi, per Gmail e Drive.").didascalia().fixedSize(horizontal: false, vertical: true).voceElenco(false)
            }
        }
        .elenco().foregroundStyle(Color.inchiostro).toggleStyle(Quadrato()).font(.body.weight(.medium))
        .pagina("Impostazioni", dopo: true, indietro: "Chiudi", id: "chiudi-impostazioni", torna: { esci() })
        .onChange(of: prefs.promemoria) { _, si in Task {
            if si, !(await Promemoria.chiedi()) { prefs.promemoria = false; negate = true }
            await Promemoria.aggiorna(libreria)
        } }
        .onChange(of: prefs.oraPromemoria) { Task { await Promemoria.aggiorna(libreria) } }
        .domanda("Notifiche disattivate", "Consentile in Impostazioni per ricevere il promemoria.", aperta: $negate, Lastra("Impostazioni", detto: "Apri Impostazioni") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { apri(u) } })
    }

    private func scelta<V: Hashable>(_ t: String, _ v: Binding<V>, _ voci: [(V, String)]) -> some View {
        RigaScelta(titolo: t, valore: v, voci: voci).voceElenco()
    }

    /// Ogni mezz'ora, più quella che avevi già scelto.
    private var orari: [(Int, String)] {
        Set(stride(from: 7 * 60, through: 23 * 60, by: 30)).union([prefs.oraPromemoria]).sorted().map { ($0, "\($0 / 60):" + String(format: "%02d", $0 % 60)) }
    }
}

/// Una scelta fra poche: la riga dice quella di adesso, toccandola si vedono tutte.
private struct RigaScelta<V: Hashable>: View {
    var titolo: String
    @Binding var valore: V
    var voci: [(V, String)]
    @State private var aperta = false
    var body: some View {
        Button { aperta = true } label: {
            HStack { Text(titolo); Spacer(minLength: 12); HStack(spacing: 5) { Text(voci.first { $0.0 == valore }?.1 ?? "").fontWeight(.bold); Freccia() } }.foregroundStyle(Color.inchiostro).frame(minHeight: 32).contentShape(.rect)
        }
        .buttonStyle(Premuta())
        .opzioni(aperte: $aperta, [Opzioni(titolo, voci.map { v in Opzione(v.1, scelta: v.0 == valore) { valore = v.0 } })])
    }
}
