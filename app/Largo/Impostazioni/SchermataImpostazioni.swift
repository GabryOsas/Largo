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
            // Finché non hai guardato niente non c'è niente da contare.
            if prefs.totali.viste > 0 { Section {
                Scritta(testo: Formati.byte(prefs.totali.liberati), larga: Misure.piena).voceElenco().listRowSeparator(.hidden)
                Text("recuperati, \(Formati.numero(prefs.totali.foto + prefs.totali.video)) foto e video eliminati su \(Formati.numero(prefs.totali.viste)) riviste. Serie più lunga: \(Formati.quanti(prefs.serie.record, "giorno", "giorni")).").fontWeight(.medium).voceElenco().accessibilityLabel("\(Formati.byte(prefs.totali.liberati)) recuperati")
            } }
            Section {
                Toggle("Raggruppa gli scatti simili", isOn: $prefs.raggruppaSimili).voceElenco()
                scelta("Quanto devono somigliarsi", $prefs.severita, [(.prudente, "Quasi identici"), (.equilibrata, "Equilibrato"), (.ampia, "Stessa scena")]).onChange(of: prefs.severita) { libreria.rifaiGruppi() }
            } header: { testata("Scatti simili") }
            Section {
                scelta("Avanza da solo", $prefs.avanzamento, [(0, "No")] + [2, 3, 5, 8].map { ($0, "Dopo \($0) secondi") })
                if prefs.avanzamento > 0 { Text("Se non tocchi niente la foto viene tenuta e si passa alla successiva.").didascalia().voceElenco() }
                Toggle("Vibrazione", isOn: $prefs.vibrazione).voceElenco()
                Toggle("Video senza audio", isOn: $prefs.videoMuti).voceElenco()
            } header: { testata("Mentre scorri") }
            Section {
                Toggle("Ricordami le foto di oggi", isOn: $prefs.promemoria).voceElenco()
                if prefs.promemoria { DatePicker("Alle", selection: ora, displayedComponents: .hourAndMinute).voceElenco() }
            } header: { testata("In questo giorno") }
            Section { scelta("Chiaro o scuro", $prefs.tema, [(.sistema, "Automatico"), (.chiaro, "Chiaro"), (.scuro, "Scuro")]) } header: { testata("Aspetto") }
            Section {
                Button { azzera = true } label: { Text("Dimentica tutte le scelte").fontWeight(.bold).foregroundStyle(Color.inchiostro).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.voceElenco()
                    .confirmationDialog("Dimenticare tutte le scelte?", isPresented: $azzera, titleVisibility: .visible) { Button("Dimentica", role: .destructive) { libreria.ricominciaDaCapo(); Stanza.dimenticaTenuti() } } message: { Text("Anche le foto segnate da eliminare tornano normali.") }
                Text("I mesi tornano da rivedere e Largo dimentica che cosa elimini di solito. Le foto non si toccano.").didascalia().voceElenco()
                Text("Le tue foto non lasciano mai l'iPhone. Largo usa la rete per scaricare i tuoi originali da iCloud e, se li colleghi, per Gmail e Drive.").didascalia().voceElenco().listRowSeparator(.hidden)
            } header: { testata("Ricomincia") }
        }
        .elenco().foregroundStyle(Color.inchiostro)
        .pagina("Impostazioni", indietro: "Chiudi", id: "chiudi-impostazioni", torna: { esci() })
        .onChange(of: prefs.promemoria) { _, si in Task {
            if si, !(await Promemoria.chiedi()) { prefs.promemoria = false; negate = true }
            await Promemoria.aggiorna(libreria)
        } }
        .onChange(of: prefs.oraPromemoria) { Task { await Promemoria.aggiorna(libreria) } }
        .alert("Notifiche disattivate", isPresented: $negate) { Button("Apri Impostazioni") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { apri(u) } }; Button("Annulla", role: .cancel) {} } message: { Text("Consentile in Impostazioni per ricevere il promemoria.") }
    }

    private func testata(_ t: String) -> some View { Text(t).font(.subheadline.weight(.bold)).foregroundStyle(Color.inchiostro).frame(maxWidth: .infinity, minHeight: Misure.testata, alignment: .bottomLeading).padding(.horizontal, Misure.margine).padding(.bottom, 4).background(Color.carta).listRowInsets(EdgeInsets()).textCase(nil).accessibilityAddTraits(.isHeader) }

    private func scelta<V: Hashable>(_ t: String, _ v: Binding<V>, _ voci: [(V, String)]) -> some View {
        Menu { Picker(t, selection: v) { ForEach(voci, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.inline) } label: {
            HStack { Text(t); Spacer(minLength: 12); Text(voci.first { $0.0 == v.wrappedValue }?.1 ?? "").fontWeight(.bold) }.foregroundStyle(Color.inchiostro).frame(minHeight: 28).contentShape(.rect)
        }.voceElenco()
    }

    private var ora: Binding<Date> {
        Binding { libreria.calendario.startOfDay(for: Date()).addingTimeInterval(Double(prefs.oraPromemoria) * 60) } set: { let c = libreria.calendario.dateComponents([.hour, .minute], from: $0); prefs.oraPromemoria = c.hour! * 60 + c.minute! }
    }
}
