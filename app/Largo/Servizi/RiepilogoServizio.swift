import SwiftUI
import Nucleo

/// Tutto quello che sta per finire nel cestino, prima che ci vada. Si sposta solo da qui.
struct RiepilogoServizio: View {
    var stanza: Stanza
    var indietro: (() -> Void)?
    var chiudi: (() -> Void)?
    @Environment(\.dismiss) private var esci
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var tenuti: [String] = []
    @State private var chiede = false
    @State private var guaio: String?
    @State private var esito: Stanza.Esito?
    /// Mentre si sposta la lista resta com'è.
    @State private var fermi: [Mucchio]?

    private var s: Servizio { stanza.servizio }
    private func fine() { chiudi?() ?? esci() }

    var body: some View {
        if let esito { FattoServizio(esito: esito, stanza: stanza, chiudi: fine) } else {
            let scelti = fermi ?? stanza.scrutinio.scelti, n = scelti.reduce(0) { $0 + $1.quanti }, b = scelti.reduce(0) { $0 + $1.byte }
            List {
                VStack(alignment: .leading, spacing: 12) {
                    Scritta(testo: scelti.isEmpty ? "0 MB" : Formati.byte(b), larga: Misure.piena, alta: 74)
                    Text(scelti.isEmpty ? "Hai tenuto tutto." : "\(scelti.allSatisfy(\.esatto) ? "" : "Circa, in ")\(s.quanti(n))" + (scelti.count > 1 ? ". Togli quello che vuoi tenere." : ".")).font(.subheadline.weight(.semibold))
                }.voceElenco().listRowSeparator(.hidden).accessibilityElement(children: .combine).accessibilityLabel("\(Formati.byte(b)), \(s.quanti(n))")
                ForEach(scelti) { m in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) { Text(m.titolo).font(.body.weight(.semibold)).lineLimit(2); Text("\(m.sotto()), \(m.peso)").font(.footnote.weight(.medium)).lineLimit(2) }
                        Spacer(minLength: 0)
                        Comando("Tieni") { Vibra.tieni(); withAnimation(fermo ? nil : .gesto) { stanza.decidi(m.id, .tieni); tenuti.append(m.id) } }.accessibilityLabel("Tieni \(m.titolo)").accessibilityIdentifier("riepilogo-tieni").disabled(fermi != nil)
                    }.voceElenco()
                }
            }
            .elenco()
            .fondo {
                VStack(alignment: .leading, spacing: 2) {
                    if !tenuti.isEmpty { RigaAnnulla(testo: tenuti.count == 1 ? "Hai tenuto una voce" : "Hai tenuto \(tenuti.count) voci") { Vibra.tieni(); withAnimation(fermo ? nil : .gesto) { if stanza.annulla() != nil { tenuti.removeLast() } } } }
                    if let p = stanza.passo, scelti.count > 1 { Avanzamento(quota: p).padding(.horizontal, Misure.margine) }
                    if !scelti.isEmpty { Text("Per 30 giorni \(n == 1 ? "resta" : "restano") nel Cestino di \(s.nome).").didascalia().padding(.horizontal, Misure.margine) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                Lastra(scelti.isEmpty ? "Fine" : "Cestina \(s.quanti(n))", ruolo: scelti.isEmpty ? nil : .destructive, lavora: fermi != nil) { if scelti.isEmpty { fine() } else { chiede = true } }.accessibilityIdentifier("servizio-cestina")
                    .confirmationDialog("Spostare \(s.quanti(n)) nel Cestino di \(s.nome)?", isPresented: $chiede, titleVisibility: .visible) { Button("Sposta nel Cestino", role: .destructive) { sposta(scelti) } } message: {
                        Text(s == .posta ? "Quello che nel frattempo hai segnato importante, con una stella o con un'etichetta resta dov'è." : scelti.contains { if case let .file(f) = $0.genere { f.condiviso } else { false } } ? "Alcuni file sono condivisi: spariscono anche per gli altri." : "Li riprendi dal Cestino di Drive.")
                    }
            }
            .pagina("Da cestinare", indietro: "Chiudi", id: "riepilogo-chiudi", torna: fine) { if let indietro { Comando("Annulla l'ultima", azione: indietro).disabled(fermi != nil) } }
            .interactiveDismissDisabled(fermi != nil)
            .alert("Non è andata a buon fine", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        }
    }

    private func sposta(_ m: [Mucchio]) {
        fermi = m
        Task {
            defer { fermi = nil }
            do { let e = try await stanza.cestina(); Vibra.riuscito(); esito = e } catch { guaio = (error as? Guasto)?.testo ?? error.localizedDescription }
        }
    }
}

/// Fatto: quanto è andato nel cestino, come avere subito lo spazio e come tornare indietro.
private struct FattoServizio: View {
    var esito: Stanza.Esito
    var stanza: Stanza
    var chiudi: () -> Void
    @Environment(\.openURL) private var apri
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var largo = false
    @State private var lavora = false
    @State private var guaio: String?

    var body: some View {
        let s = stanza.servizio
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Parola(Formati.byte(esito.byte)).fill(Color.inchiostro).frame(width: largo ? Misure.piena : Muro.stretto, height: 74).padding(.top, 18)
                    .accessibilityElement().accessibilityLabel(Formati.byte(esito.byte)).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("fatto")
                Text("\(esito.esatto ? "" : "Circa, in ")\(s.quanti(esito.quanti)) nel Cestino di \(s.nome)").font(.subheadline.weight(.semibold)).padding(.top, 14)
                if esito.rimasti > 0 { Text(s == .posta ? "\(s.quanti(esito.rimasti)) \(esito.rimasti == 1 ? "è rimasta" : "sono rimaste") al loro posto: adesso sono protette." : "\(s.quanti(esito.rimasti)) non si \(esito.rimasti == 1 ? "può" : "possono") spostare.").font(.subheadline.weight(.medium)).padding(.top, 8) }
                Text("Il Cestino occupa ancora spazio. Google lo svuota da solo fra 30 giorni, oppure lo svuoti tu adesso.").font(.body.weight(.medium)).padding(.top, 28)
                HStack(spacing: 24) {
                    Comando("Apri il Cestino") { apri(s.cestino) }
                    Comando(lavora ? "Rimetto" : "Rimetti tutto a posto") { lavora = true; Task { do { try await stanza.ripristina(esito); chiudi() } catch { guaio = (error as? Guasto)?.testo ?? error.localizedDescription; lavora = false } } }.disabled(lavora).accessibilityIdentifier("servizio-rimetti")
                }.padding(.top, 6)
                if !esito.iscrizioni.isEmpty {
                    Text("Per non riceverne più").font(.body.weight(.bold)).padding(.top, 28).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                    ForEach(esito.iscrizioni) { m in
                        Rectangle().fill(Color.inchiostro.opacity(0.25)).frame(height: 1)
                        HStack { Text(m.titolo).font(.body.weight(.medium)).lineLimit(1); Spacer(minLength: 12); Disiscrizione(mucchio: m) }.frame(minHeight: 48)
                    }
                }
            }.foregroundStyle(Color.inchiostro).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.bottom, 24)
        }
        .fondo { Lastra("Fine", azione: chiudi).accessibilityIdentifier("fatto-fine") }
        .background(Color.carta.ignoresSafeArea())
        .alert("Non è andata a buon fine", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        .task { try? await Task.sleep(for: .milliseconds(250)); withAnimation(fermo ? nil : .spring(response: 0.6, dampingFraction: 0.8)) { largo = true } }
    }
}
