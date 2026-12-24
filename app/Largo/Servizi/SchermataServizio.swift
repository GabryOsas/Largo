import SwiftUI
import UIKit
import Nucleo

/// Gmail o Drive: che cosa pesa, diviso in mucchi. Si scorre come le foto oppure si sceglie dalla lista.
struct SchermataServizio: View {
    var stanza: Stanza
    @Environment(\.dismiss) private var esci
    @State private var google = Google.condiviso
    @State private var scorre = false
    @State private var rivede = false
    @State private var scollega = false
    @State private var dentro: Mucchio?
    @State private var aperte = Set<String>()

    private var s: Servizio { stanza.servizio }

    var body: some View {
        Group { if google.collegati.contains(s) { elenco } else { Collegamento(stanza: stanza) } }
            .pagina(s.nome, dopo: true, indietro: "Spazio", torna: { esci() }) {
                if google.collegati.contains(s) { if !google.finti { Comando("Scollega") { scollega = true } } }
                // Un codice scritto bene ma di un altro progetto si scopre solo sulla pagina di Google: si deve poter cambiare.
                else if google.accesso != nil { Comando("Cambia codice") { withAnimation(.quieta) { google.cliente = "" } } }
            }
            .confirmationDialog("Scollegare \(s.nome)?", isPresented: $scollega, titleVisibility: .visible) {
                Button("Scollega", role: .destructive) { Task { await google.scollega(s); stanza.chiudi() } }
            } message: { Text("Largo dimentica l'accesso e toglie il permesso anche da Google. Non cambia niente \(s == .posta ? "nella posta" : "nei file").") }
            .onAppear { stanza.apri() }
            .onChange(of: google.collegati) { stanza.apri() }
            .fullScreenCover(isPresented: $scorre) { MazzoServizio(stanza: stanza) }
            .fullScreenCover(isPresented: $rivede) { RiepilogoServizio(stanza: stanza) }
            .sheet(item: $dentro) { DentroMucchio(mucchio: $0, servizio: s).presentationDetents([.medium, .large]) }
    }

    private var elenco: some View {
        let x = stanza.scrutinio, tutti = x.tutti, resto = x.daVedere, scelti = x.scelti
        return List {
            Section {
                testa(tutti, resto).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                if stanza.fase == .legge {
                    VStack(alignment: .leading, spacing: 10) { Text(stanza.frase).font(.subheadline.weight(.medium)).monospacedDigit(); if s == .posta { Avanzamento(quota: stanza.quota) } }.voceElenco().listRowSeparator(.hidden)
                }
                if case let .guasta(t) = stanza.fase { VStack(alignment: .leading, spacing: 4) { Text(t).font(.subheadline.weight(.medium)); Tasto("Riprova", simbolo: "arrow.clockwise", piccolo: true) { stanza.leggi() } }.voceElenco().listRowSeparator(.hidden) }
            }
            ForEach(x.sezioni) { z in
                let quante = aperte.contains(z.id) ? z.mucchi.count : 8
                Section {
                    ForEach(z.mucchi.prefix(quante)) { m in
                        RigaDaScegliere(titolo: m.titolo, sotto: m.sotto(), peso: m.peso, scelta: x.scelta(m.id) == .elimina, id: m.titolo, apri: { dentro = m }) { stanza.decidi(m.id, x.scelta(m.id) == .elimina ? .nessuna : .elimina) }.voceElenco()
                    }
                    if z.mucchi.count > quante { Tasto("Mostra gli altri \(Formati.numero(z.mucchi.count - quante))") { withAnimation(.quieta) { _ = aperte.insert(z.id) } }.voceElenco().listRowSeparator(.hidden) }
                } header: {
                    VStack(alignment: .leading, spacing: 2) { Text(z.titolo).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader); if let n = z.nota { Text(n).font(.footnote.weight(.medium)) } }
                        .foregroundStyle(Color.inchiostro).frame(maxWidth: .infinity, minHeight: Misure.testata, alignment: .leading).padding(.horizontal, Misure.margine).background(Color.carta).listRowInsets(EdgeInsets()).textCase(nil)
                }
            }
        }
        .elenco().accessibilityIdentifier("servizio")
        .fondo {
            if !scelti.isEmpty { Lastra("Rivedi \(s.quanti(scelti.reduce(0) { $0 + $1.quanti }))") { rivede = true }.accessibilityIdentifier("servizio-rivedi") }
            else if !resto.isEmpty { Lastra("Guardali uno alla volta") { scorre = true }.accessibilityIdentifier("servizio-scorri") }
        }
    }

    @ViewBuilder private func testa(_ tutti: [Mucchio], _ resto: [Mucchio]) -> some View {
        let b = tutti.reduce(0) { $0 + $1.byte }, n = tutti.reduce(0) { $0 + $1.quanti }
        VStack(alignment: .leading, spacing: 10) {
            TestaServizio(servizio: s, sotto: tutti.isEmpty ? (stanza.fase == .pronta ? (s == .posta ? "Nella posta non c'è niente da proporti." : "In Drive non c'è niente di doppio, grande o fermo.") : "Un momento.") : (tutti.allSatisfy(\.esatto) ? "" : "Circa ") + "\(Formati.byte(b)) da rivedere, in \(s.quanti(n)).")
            if let d = stanza.spazio { Text("\(Formati.byte(d.usato)) occupati" + (d.totale.map { " su \(Formati.byte($0))" } ?? "") + (d.cestino > 0 ? ", di cui \(Formati.byte(d.cestino)) nel Cestino." : ".")).font(.subheadline.weight(.medium)).padding(.horizontal, Misure.margine) }
            if !stanza.scrutinio.scelti.isEmpty, !resto.isEmpty { Tasto("Guardali uno alla volta") { scorre = true }.padding(.horizontal, Misure.margine).accessibilityIdentifier("servizio-scorri") }
        }.padding(.bottom, 8)
    }
}

/// In cima a Gmail e Drive: il nome con il suo marchio, e che cosa c'è qui.
private struct TestaServizio: View {
    var servizio: Servizio
    var sotto: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) { Nome(servizio.nome, alta: Misure.titolo); Spacer(minLength: 12); Image(servizio.marchio).resizable().scaledToFit().frame(width: 50, height: 40).accessibilityHidden(true) }
            Text(sotto).font(.subheadline.weight(.medium)).foregroundStyle(Color.inchiostro).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, Misure.margine).padding(.top, 12)
    }
}

/// Che cosa c'è in un mucchio, prima di decidere.
struct DentroMucchio: View {
    var mucchio: Mucchio
    var servizio: Servizio
    @Environment(\.dismiss) private var esci
    @Environment(\.openURL) private var apri

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(mucchio.titolo).font(.title2.weight(.bold)).padding(.top, 8)
                Text("\(mucchio.sotto()), \(mucchio.peso)").font(.body.weight(.medium))
                ForEach(mucchio.esempi, id: \.self) { e in VStack(alignment: .leading, spacing: 10) { Filo(); Text(e).font(.body) } }
                if case let .copie(f) = mucchio.genere { Text("Resta \(f[0].nome), \(f[0].condiviso ? "che è condiviso" : "la prima che hai caricato").").didascalia() }
                HStack(spacing: 8) {
                    if let u = dove { Tasto(servizio == .posta ? "Apri in Gmail" : "Apri in Drive", simbolo: "arrow.up.right", piccolo: true) { apri(u) } }
                    Disiscrizione(mucchio: mucchio)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.bottom, 24)
        }
        .pagina(indietro: "Chiudi", id: "mucchio-chiudi", torna: { esci() })
    }

    private var dove: URL? {
        switch mucchio.genere {
        case let .mittente(m): URL(string: "https://mail.google.com/mail/#search/" + Richiesta.codifica("from:" + m.mittente.indirizzo))
        case .codici: nil
        case let .messaggio(m): URL(string: "https://mail.google.com/mail/#all/" + Richiesta.codifica(m.id))
        case let .copie(f): f[0].link
        case let .file(f): f.link
        }
    }
}

/// Smettere di ricevere: la richiesta parte solo dopo il sì.
struct Disiscrizione: View {
    var mucchio: Mucchio
    @Environment(\.openURL) private var apri
    @State private var chiede = false
    @State private var stato: String?

    var body: some View {
        switch mucchio.iscrizione {
        case .nessuna: EmptyView()
        case let .pagina(u): Tasto("Disiscriviti", piccolo: true) { apri(u) }.accessibilityHint("Apre la pagina del mittente")
        case .unTocco:
            Tasto(stato ?? "Disiscriviti", piccolo: true) { chiede = true }.disabled(stato != nil)
                .confirmationDialog("Disiscriverti da \(mucchio.titolo)?", isPresented: $chiede, titleVisibility: .visible) {
                    Button("Disiscrivimi") { stato = "Mando"; Task { stato = await Google.condiviso.finti ? "Richiesta mandata" : Rete.disiscrivi(mucchio.iscrizione) ? "Richiesta mandata" : nil; if stato == nil { rifiuto = true } } }
                } message: { Text("Largo manda la richiesta al mittente. Può volerci qualche giorno.") }
                .alert("Il mittente non ha risposto", isPresented: $rifiuto) { Button("OK") {} } message: { Text("Riprova più tardi, oppure disiscriviti da uno dei suoi messaggi.") }
        }
    }
    @State private var rifiuto = false
}

/// Prima di collegarsi: che cosa vede Largo, che cosa può fare, e il codice che serve la prima volta.
private struct Collegamento: View {
    var stanza: Stanza
    @State private var google = Google.condiviso
    @State private var lavora = false
    @State private var guaio: String?
    @State private var testo = ""
    @FocusState private var scrive: Bool

    var body: some View {
        let s = stanza.servizio, pronto = google.accesso != nil
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TestaServizio(servizio: s, sotto: s == .posta ? "Trova newsletter, codici scaduti e allegati pesanti, e li sposta nel Cestino quando lo dici tu." : "Trova file doppi, grandi o fermi da anni, e li sposta nel Cestino quando lo dici tu.")
                VStack(alignment: .leading, spacing: 18) {
                    if let g = guaio ?? (stanza.fase == .ferma ? nil : guasto) { Text(g).font(.body.weight(.semibold)).foregroundStyle(Color.inchiostro).accessibilityIdentifier("servizio-guaio") }
                    riga(s == .posta ? "Legge chi scrive, l'oggetto, la data e il peso" : "Legge nomi, pesi e date dei file", s == .posta ? "Mai il testo dei messaggi." : "Mai quello che c'è dentro.")
                    riga("Sposta nel Cestino, non elimina", "Da lì riprendi tutto per 30 giorni.")
                    riga("Parla solo con Google", "L'accesso resta nel Portachiavi di questo iPhone.")
                    if !pronto { codice }
                }.padding(.horizontal, Misure.margine).padding(.vertical, 20)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .fondo {
            if pronto {
                Lastra("Collega \(s.nome)", lavora: lavora) {
                    lavora = true; guaio = nil
                    Task { do { try await google.collega(s); stanza.leggi() } catch { guaio = (error as? Guasto)?.testo ?? error.localizedDescription }; lavora = false }
                }.accessibilityIdentifier("servizio-collega")
            } else { Lastra("Continua") { usa(testo) }.disabled(testo.isEmpty).accessibilityIdentifier("servizio-codice") }
        }
    }

    private var guasto: String? { if case let .guasta(t) = stanza.fase { t } else { nil } }

    private var codice: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("La prima volta serve un codice tuo").font(.headline).accessibilityAddTraits(.isHeader)
            Passo(numero: 1, testo: "Dal computer crea un progetto personale su console.cloud.google.com")
            Passo(numero: 2, testo: "Attiva Gmail API e Google Drive API")
            Passo(numero: 3, testo: "Crea un client OAuth di tipo iOS e copia il suo ID")
            HStack(spacing: 12) {
                TextField("ID client", text: $testo, prompt: Text("ID client").foregroundStyle(Color.inchiostro.opacity(0.5)), axis: .vertical).lineLimit(1...3)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable).focused($scrive).accessibilityIdentifier("servizio-id")
                    // Il campo va a capo da solo: il tasto Invio conferma.
                    .submitLabel(.done).onChange(of: testo) { if testo.contains("\n") { usa(testo) } }
                Tasto("Incolla", simbolo: "doc.on.clipboard", piccolo: true) { if let t = UIPasteboard.general.string { usa(t) } }
            }
            Rectangle().fill(Color.inchiostro).frame(height: 2)
        }.padding(.top, 10)
    }

    private func usa(_ t: String) {
        testo = t.trimmingCharacters(in: .whitespacesAndNewlines); scrive = false
        guard Accesso(testo) != nil else { guaio = "Questo non è un ID client: deve finire con .apps.googleusercontent.com"; return }
        guaio = nil; withAnimation(.quieta) { google.cliente = testo }
    }

    private func riga(_ t: String, _ s: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(s).font(.subheadline) }.accessibilityElement(children: .combine) }
}
