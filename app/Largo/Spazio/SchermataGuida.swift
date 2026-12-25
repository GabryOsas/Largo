import SwiftUI

/// iOS non permette a un'app di toccare i dati delle altre: qui ci sono i passaggi esatti e il pulsante per arrivarci.
struct SchermataGuida: View {
    @Environment(\.dismiss) private var esci
    @Environment(\.accessibilityReduceMotion) private var fermo
    /// Una spiegazione per volta: aprendone un'altra questa si chiude.
    @State private var aperta: String? = "Foto"
    private struct Voce: Identifiable { var id: String { nome }; var nome: String, dove: String, passi: [String], nota: String?, apri: String?, sempre = false }

    private static let voci: [Voce] = [
        Voce(nome: "Foto", dove: "Eliminati di recente", passi: ["Apri Raccolte", "Scorri fino in fondo e tocca Eliminati di recente", "Tocca Seleziona, poi il pulsante con i tre puntini", "Tocca Elimina tutto"], nota: "È il passo che libera davvero lo spazio di foto e video.", apri: "photos-redirect://", sempre: true),
        Voce(nome: "Safari", dove: "Dati dei siti", passi: ["Apri Impostazioni e tocca App, poi Safari", "Tocca Avanzate, poi Dati dei siti web", "Tocca Rimuovi tutti i dati dei siti web"], nota: "Alcuni siti ti chiederanno di nuovo l'accesso. La cronologia resta.", apri: nil, sempre: true),
        Voce(nome: "Messaggi", dove: "Allegati e conversazioni vecchie", passi: ["Apri Impostazioni e tocca Generali, poi Spazio iPhone", "Tocca Messaggi", "Controlla gli allegati più grandi ed elimina quelli che non servono"], nota: nil, apri: nil, sempre: true),
        Voce(nome: "App che non usi", dove: "Spazio iPhone", passi: ["Apri Impostazioni e tocca Generali, poi Spazio iPhone", "Tocca un'app: sotto il nome c'è l'ultima volta che l'hai aperta", "Tocca Disinstallare l'app per tenere i documenti, Elimina app per togliere tutto"], nota: "Per le app con una cache enorme e nessun modo di svuotarla, eliminarle e reinstallarle la azzera.", apri: nil, sempre: true),
        Voce(nome: "WhatsApp", dove: "Foto e video delle chat", passi: ["Apri le impostazioni di WhatsApp", "Cerca la voce su spazio e dati, poi la gestione dello spazio", "Guarda i file più grandi e quelli inoltrati molte volte, scegli ed elimina"], nota: "I file eliminati da WhatsApp restano in Foto se li avevi salvati.", apri: "whatsapp://"),
        Voce(nome: "Telegram", dove: "Cache", passi: ["Apri le impostazioni di Telegram", "Cerca la voce su dati e archivio, poi l'uso della memoria", "Svuota la cache: i file restano nel cloud di Telegram"], nota: nil, apri: "tg://"),
        Voce(nome: "Spotify", dove: "Cache", passi: ["Tocca la tua immagine del profilo, poi Impostazioni e privacy", "Tocca Risparmio dati e modalità offline", "Sotto Memoria tocca Cancella accanto a Cancella cache"], nota: "I brani scaricati restano.", apri: "spotify://"),
        Voce(nome: "TikTok", dove: "Cache e download", passi: ["Apri il profilo e poi le impostazioni", "Cerca la voce per liberare spazio", "Svuota la cache"], nota: nil, apri: "tiktok://"),
        Voce(nome: "Instagram", dove: "Cache", passi: ["Instagram non ha un pulsante per svuotarla", "Eliminala da Spazio iPhone e reinstallala: l'account non si tocca"], nota: "Prima pubblica o salva le bozze: con l'app si cancellano.", apri: "instagram://")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Titolo("Altre app", "iOS non lascia toccare i loro dati. Ecco dove li trovi tu.", detto: "Le altre app. iOS non lascia toccare i loro dati. Ecco dove li trovi tu.")
                Filo().padding(.horizontal, Misure.margine)
                ForEach(Self.voci.filter { v in v.sempre || (v.apri.flatMap(URL.init).map { UIApplication.shared.canOpenURL($0) } ?? false) }) { v in
                    let si = aperta == v.id
                    VStack(alignment: .leading, spacing: 0) {
                        Button { withAnimation(fermo ? nil : .gesto) { aperta = si ? nil : v.id } } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) { Text(v.nome).font(.body.weight(.bold)); Text(v.dove).font(.subheadline).foregroundStyle(Color.inchiostro.opacity(0.78)) }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.down").font(.footnote.weight(.bold)).opacity(0.55).rotationEffect(.degrees(si ? 180 : 0))
                            }.frame(minHeight: Misure.voce).contentShape(.rect)
                        }.buttonStyle(Premuta()).accessibilityLabel("\(v.nome), \(v.dove)").accessibilityValue(si ? "Aperta" : "Chiusa").accessibilityIdentifier("guida-\(v.nome)")
                        if si {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(v.passi.enumerated()), id: \.offset) { i, p in Passo(numero: i + 1, testo: p) }
                                if let n = v.nota { Text(n).didascalia().fixedSize(horizontal: false, vertical: true).padding(.top, 12) }
                                if let a = v.apri, let u = URL(string: a) { Link(destination: u) { Tasto.Scritta(testo: "Apri \(v.nome)", simbolo: "arrow.up.right") }.padding(.top, 10) }
                            }.padding(.bottom, 16).transition(.opacity)
                        }
                        Filo()
                    }.padding(.horizontal, Misure.margine)
                }
            }.foregroundStyle(Color.inchiostro).padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .pagina("Le altre app", dopo: true, indietro: "Spazio", torna: { esci() })
    }
}
