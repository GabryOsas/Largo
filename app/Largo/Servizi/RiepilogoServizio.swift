import SwiftUI
import Nucleo

/// Tutto quello che sta per finire nel cestino, prima che ci vada. Si sposta solo da qui.
struct RiepilogoServizio: View {
    var stanza: Stanza
    var indietro: (() -> Void)?
    var chiudi: (() -> Void)?
    @Environment(\.dismiss) private var esci
    @Environment(\.accessibilityReduceMotion) private var fermo
    /// Quello che era segnato aprendo la pagina: resta in elenco anche se cambi idea.
    @State private var lista: [Mucchio] = []
    @State private var chiede = false
    @State private var guaio: String?
    @State private var esito: Stanza.Esito?
    /// Mentre si sposta la lista resta com'è.
    @State private var fermi: [Mucchio]?

    private var s: Servizio { stanza.servizio }
    private func fine() { chiudi?() ?? esci() }

    var body: some View {
        if let esito { FattoServizio(esito: esito, stanza: stanza, chiudi: fine) } else {
            let scelti = fermi ?? stanza.scrutinio.scelti, n = scelti.reduce(0) { $0 + $1.quanti }, b = scelti.reduce(0) { $0 + $1.byte }, presi = Set(scelti.map(\.id))
            List {
                VStack(alignment: .leading, spacing: 14) {
                    Nome(scelti.isEmpty ? "0 MB" : Formati.byte(b), alta: Misure.cifra)
                    Text(scelti.isEmpty ? "Resta tutto: niente va nel Cestino." : "\(scelti.allSatisfy(\.esatto) ? "" : "Circa, in ")\(s.quanti(n)). Togli la spunta a quello che vuoi tenere.").font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                }.voceElenco().listRowSeparator(.hidden).accessibilityElement(children: .combine).accessibilityLabel("\(Formati.byte(b)), \(s.quanti(n))")
                ForEach(lista) { m in
                    let si = presi.contains(m.id)
                    RigaDaScegliere(titolo: m.titolo, sotto: m.sotto(), peso: m.peso, scelta: si, id: m.titolo) { cambia([m], si ? .tieni : .elimina) }.opacity(si ? 1 : 0.5).voceElenco()
                }
            }
            .elenco()
            .fondo {
                VStack(alignment: .leading, spacing: 6) {
                    if let p = stanza.passo, scelti.count > 1 { Avanzamento(quota: p) }
                    if !scelti.isEmpty { Text("Per 30 giorni \(n == 1 ? "resta" : "restano") nel Cestino di \(s.nome).").didascalia() }
                    if scelti.isEmpty { Tasto("Rimetti tutto da cestinare", simbolo: "arrow.uturn.backward") { cambia(lista, .elimina) }.accessibilityIdentifier("rimetti-tutte") }
                    else { Tasto("Non cestinare niente") { cambia(scelti, .tieni) }.disabled(fermi != nil).accessibilityIdentifier("tieni-tutte") }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 10).padding(.bottom, 12).overlay(alignment: .top) { Filo() }
                Lastra(scelti.isEmpty ? "Fine" : "Cestina \(s.quanti(n))", ruolo: scelti.isEmpty ? nil : .destructive, lavora: fermi != nil) { if scelti.isEmpty { fine() } else { chiede = true } }.accessibilityIdentifier("servizio-cestina")
                    .confirmationDialog("Spostare \(s.quanti(n)) nel Cestino di \(s.nome)?", isPresented: $chiede, titleVisibility: .visible) { Button("Sposta nel Cestino", role: .destructive) { sposta(scelti) } } message: {
                        Text(s == .posta ? "Quello che nel frattempo hai segnato importante, con una stella o con un'etichetta resta dov'è." : scelti.contains { if case let .file(f) = $0.genere { f.condiviso } else { false } } ? "Alcuni file sono condivisi: spariscono anche per gli altri." : "Li riprendi dal Cestino di Drive.")
                    }
            }
            .modifier(Testa(indietro: indietro, fine: fine, lavora: fermi != nil))
            .onAppear { if lista.isEmpty { lista = stanza.scrutinio.scelti } }
            .interactiveDismissDisabled(fermi != nil)
            .alert("Non è andata a buon fine", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        }
    }

    private func cambia(_ m: [Mucchio], _ x: Scelta) { guard fermi == nil else { return }; Vibra.tieni(); withAnimation(fermo ? nil : .quieta) { for y in m { stanza.decidi(y.id, x) } } }

    private struct Testa: ViewModifier {
        var indietro: (() -> Void)?
        var fine: () -> Void
        var lavora: Bool
        func body(content: Content) -> some View {
            if let indietro { content.pagina("Da cestinare", indietro: lavora ? nil : "Ultimo", id: "riepilogo-indietro", torna: indietro) { Comando("Chiudi", azione: fine).disabled(lavora).accessibilityIdentifier("riepilogo-chiudi") } }
            else { content.pagina("Da cestinare", indietro: lavora ? nil : "Indietro", id: "riepilogo-chiudi", torna: fine) }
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
                CifraLarga(testo: Formati.byte(esito.byte), larga: largo).padding(.top, 12)
                Text("\(esito.esatto ? "" : "Circa, in ")\(s.quanti(esito.quanti)) nel Cestino di \(s.nome)").font(.subheadline.weight(.medium)).padding(.top, 14)
                if esito.rimasti > 0 { Text(s == .posta ? "\(s.quanti(esito.rimasti)) \(esito.rimasti == 1 ? "è rimasta" : "sono rimaste") al loro posto: adesso sono protette." : "\(s.quanti(esito.rimasti)) non si \(esito.rimasti == 1 ? "può" : "possono") spostare.").font(.subheadline.weight(.medium)).padding(.top, 8) }
                Text("Il Cestino occupa ancora spazio. Google lo svuota da solo fra 30 giorni, oppure lo svuoti tu adesso.").font(.body.weight(.medium)).padding(.top, 28)
                HStack(spacing: 8) {
                    Tasto("Apri il Cestino", simbolo: "arrow.up.right", piccolo: true) { apri(s.cestino) }
                    Tasto(lavora ? "Rimetto" : "Rimetti tutto a posto", piccolo: true) { lavora = true; Task { do { try await stanza.ripristina(esito); chiudi() } catch { guaio = (error as? Guasto)?.testo ?? error.localizedDescription; lavora = false } } }.disabled(lavora).accessibilityIdentifier("servizio-rimetti")
                }.padding(.top, 14)
                if !esito.iscrizioni.isEmpty {
                    Text("Per non riceverne più").font(.title3.weight(.bold)).padding(.top, 28).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                    ForEach(esito.iscrizioni) { m in
                        Filo()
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
