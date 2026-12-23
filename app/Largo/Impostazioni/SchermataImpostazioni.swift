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
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Foto e video eliminati", value: Formati.numero(prefs.totali.foto + prefs.totali.video))
                    LabeledContent("Spazio recuperato", value: Formati.byte(prefs.totali.liberati))
                    LabeledContent("Foto riviste", value: Formati.numero(prefs.totali.viste))
                    LabeledContent("Serie più lunga", value: Formati.quanti(prefs.serie.record, "giorno", "giorni"))
                }
                Section {
                    Toggle("Raggruppa gli scatti simili", isOn: $prefs.raggruppaSimili)
                    Picker("Quanto devono somigliarsi", selection: $prefs.severita) { Text("Quasi identici").tag(Severita.prudente); Text("Equilibrato").tag(Severita.equilibrata); Text("Stessa scena").tag(Severita.ampia) }
                        .onChange(of: prefs.severita) { libreria.rifaiGruppi() }
                } header: { Text("Scatti simili") }
                Section {
                    Picker("Avanza da solo", selection: $prefs.avanzamento) { Text("No").tag(0); ForEach([2, 3, 5, 8], id: \.self) { Text("Dopo \($0) secondi").tag($0) } }
                    Toggle("Vibrazione", isOn: $prefs.vibrazione)
                    Toggle("Video senza audio", isOn: $prefs.videoMuti)
                } header: { Text("Mentre scorri") } footer: { if prefs.avanzamento > 0 { Text("Se non tocchi niente la foto viene tenuta e si passa alla successiva.") } }
                Section {
                    Toggle("Ricordami le foto di oggi", isOn: $prefs.promemoria)
                    if prefs.promemoria { DatePicker("Alle", selection: ora, displayedComponents: .hourAndMinute) }
                } header: { Text("In questo giorno") }
                Section { Picker("Aspetto", selection: $prefs.tema) { Text("Automatico").tag(Preferenze.Tema.sistema); Text("Chiaro").tag(Preferenze.Tema.chiaro); Text("Scuro").tag(Preferenze.Tema.scuro) } }
                Section {
                    Button("Dimentica tutte le scelte", role: .destructive) { azzera = true }
                } footer: { Text("I mesi tornano da rivedere e Largo dimentica che cosa elimini di solito. Le foto non si toccano.") }
                Section { NavigationLink("Riconoscimenti e licenze") { Licenze() } } footer: { Text("Le tue foto non lasciano mai l'iPhone. Largo usa la rete solo per scaricare i tuoi originali da iCloud e per i nomi dei luoghi sulla mappa di Apple.") }
            }
            .navigationTitle("Impostazioni").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { esci() }.accessibilityIdentifier("chiudi-impostazioni") } }
        }
        .onChange(of: prefs.promemoria) { _, si in Task {
            if si, !(await Promemoria.chiedi()) { prefs.promemoria = false; negate = true }
            await Promemoria.aggiorna(libreria)
        } }
        .onChange(of: prefs.oraPromemoria) { Task { await Promemoria.aggiorna(libreria) } }
        .confirmationDialog("Dimenticare tutte le scelte?", isPresented: $azzera, titleVisibility: .visible) { Button("Dimentica", role: .destructive) { libreria.ricominciaDaCapo() } } message: { Text("Anche le foto segnate da eliminare tornano normali.") }
        .alert("Notifiche disattivate", isPresented: $negate) { Button("Apri Impostazioni") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { apri(u) } }; Button("Annulla", role: .cancel) {} } message: { Text("Consentile in Impostazioni per ricevere il promemoria.") }
    }

    private var ora: Binding<Date> {
        Binding { libreria.calendario.startOfDay(for: Date()).addingTimeInterval(Double(prefs.oraPromemoria) * 60) } set: { let c = libreria.calendario.dateComponents([.hour, .minute], from: $0); prefs.oraPromemoria = c.hour! * 60 + c.minute! }
    }
}

private struct Licenze: View {
    var body: some View {
        List {
            Section("Modelli") {
                voce("Real-ESRGAN", "Xintao Wang e altri. Licenza BSD 3-Clause.\n\nCopyright (c) 2021, Xintao Wang. All rights reserved. Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:\n\n1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.\n\n2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.\n\n3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.\n\nThis software is provided by the copyright holders and contributors \"as is\" and any express or implied warranties, including, but not limited to, the implied warranties of merchantability and fitness for a particular purpose are disclaimed. In no event shall the copyright holder or contributors be liable for any direct, indirect, incidental, special, exemplary, or consequential damages (including, but not limited to, procurement of substitute goods or services; loss of use, data, or profits; or business interruption) however caused and on any theory of liability, whether in contract, strict liability, or tort (including negligence or otherwise) arising in any way out of the use of this software, even if advised of the possibility of such damage.")
                voce("DDColor", "Xiaoyang Kang e altri, Alibaba DAMO Academy. Licenza Apache 2.0. Conversione Core ML di Daisuke Majima. Pesi compressi per Largo.")
            }
            if !Brano.compresi.isEmpty { Section("Musiche") { ForEach(Brano.compresi) { voce($0.nome, [$0.autore, "Pubblico dominio, CC0 1.0"].compactMap { $0 }.joined(separator: ". ")) } } }
        }.navigationTitle("Licenze").navigationBarTitleDisplayMode(.inline)
    }
    private func voce(_ t: String, _ d: String) -> some View { VStack(alignment: .leading, spacing: 4) { Text(t).font(.headline); Text(d).font(.footnote).foregroundStyle(.secondary) }.padding(.vertical, 2) }
}
