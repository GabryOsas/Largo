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
                TitoloSezione("Scatti simili").padding(.top, -20).voceTitolo()
                Toggle("Raggruppa gli scatti simili", isOn: $prefs.raggruppaSimili).voceElenco()
                scelta("Quanto devono somigliarsi", $prefs.severita, [(.prudente, "Quasi identici"), (.equilibrata, "Equilibrato"), (.ampia, "Stessa scena")]).onChange(of: prefs.severita) { libreria.rifaiGruppi() }
            }
            Group {
                TitoloSezione("Mentre scorri").voceTitolo()
                scelta("Avanza da solo", $prefs.avanzamento, [(0, "No")] + [2, 3, 5, 8].map { ($0, "Dopo \($0) secondi") })
                if prefs.avanzamento > 0 { Text("Se non tocchi niente la foto viene tenuta e si passa alla successiva.").didascalia().voceElenco() }
                Toggle("Vibrazione", isOn: $prefs.vibrazione).voceElenco()
                Toggle("Video senza audio", isOn: $prefs.videoMuti).voceElenco()
            }
            Group {
                TitoloSezione("In questo giorno").voceTitolo()
                Toggle("Ricordami le foto di oggi", isOn: $prefs.promemoria).voceElenco()
                if prefs.promemoria { DatePicker("Alle", selection: ora, displayedComponents: .hourAndMinute).voceElenco() }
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
                Tasto("Dimentica tutte le scelte") { azzera = true }.voceElenco().listRowSeparator(.hidden)
                    .confirmationDialog("Dimenticare tutte le scelte?", isPresented: $azzera, titleVisibility: .visible) { Button("Dimentica", role: .destructive) { libreria.ricominciaDaCapo(); Stanza.dimenticaTenuti() } } message: { Text("Anche le foto segnate da eliminare tornano normali.") }
                Text("Le tue foto non lasciano mai l'iPhone. Largo usa la rete per scaricare i tuoi originali da iCloud e, se li colleghi, per Gmail e Drive.").didascalia().fixedSize(horizontal: false, vertical: true).voceElenco().listRowSeparator(.hidden)
            }
        }
        .elenco().foregroundStyle(Color.inchiostro)
        .pagina("Impostazioni", dopo: true, indietro: "Chiudi", id: "chiudi-impostazioni", torna: { esci() })
        .onChange(of: prefs.promemoria) { _, si in Task {
            if si, !(await Promemoria.chiedi()) { prefs.promemoria = false; negate = true }
            await Promemoria.aggiorna(libreria)
        } }
        .onChange(of: prefs.oraPromemoria) { Task { await Promemoria.aggiorna(libreria) } }
        .alert("Notifiche disattivate", isPresented: $negate) { Button("Apri Impostazioni") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { apri(u) } }; Button("Annulla", role: .cancel) {} } message: { Text("Consentile in Impostazioni per ricevere il promemoria.") }
    }

    private func scelta<V: Hashable>(_ t: String, _ v: Binding<V>, _ voci: [(V, String)]) -> some View {
        Menu { Picker(t, selection: v) { ForEach(voci, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.inline) } label: {
            HStack { Text(t); Spacer(minLength: 12); HStack(spacing: 5) { Text(voci.first { $0.0 == v.wrappedValue }?.1 ?? "").fontWeight(.semibold); Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).opacity(0.6) } }.foregroundStyle(Color.inchiostro).frame(minHeight: 28).contentShape(.rect)
        }.voceElenco()
    }

    private var ora: Binding<Date> {
        Binding { libreria.calendario.startOfDay(for: Date()).addingTimeInterval(Double(prefs.oraPromemoria) * 60) } set: { let c = libreria.calendario.dateComponents([.hour, .minute], from: $0); prefs.oraPromemoria = c.hour! * 60 + c.minute! }
    }
}
