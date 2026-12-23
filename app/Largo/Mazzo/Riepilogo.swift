import SwiftUI
import Nucleo

/// Tutto quello che sta per essere eliminato, sotto gli occhi, prima che succeda.
struct Riepilogo: View {
    /// Le foto viste in una sessione; senza, mostra tutte quelle segnate.
    var sessione: [String]?
    var titolo = "Da eliminare"
    var indietro: (() -> Void)?
    var chiudi: (() -> Void)?
    @Environment(Libreria.self) private var libreria
    @Environment(\.dismiss) private var esci
    @State private var lista: [String] = []
    @State private var tutte = false
    @State private var lavora = false
    @State private var guaio: String?
    @State private var esito: Libreria.Pulizia?

    private var segnate: [String] { lista.filter { libreria.decisioni.scelta($0) == .elimina } }

    var body: some View {
        if let esito {
            Fatto(pulizia: esito) { chiudi?() ?? esci() }.transition(.opacity)
        } else {
            NavigationStack {
                ScrollView {
                    intestazione
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Misure.fessura), count: 3), spacing: Misure.fessura) {
                        ForEach(lista, id: \.self) { id in
                            Casella(id: id, segnata: libreria.decisioni.scelta(id) == .elimina) {
                                Vibra.tieni()
                                withAnimation(.quieta) { libreria.correggi([id], libreria.decisioni.scelta(id) == .elimina ? .tieni : .elimina) }
                            }
                        }
                    }
                    if altre > 0 {
                        Button("Mostra anche le altre \(Formati.numero(altre)) già segnate") { withAnimation(.quieta) { tutte = true; riempi() } }.font(.subheadline).padding(.vertical, 22)
                    }
                }
                .background(Color(.systemBackground))
                .safeAreaBar(edge: .bottom) { piede }
                .toolbar {
                    if let indietro { ToolbarItem(placement: .topBarLeading) { Button("Annulla l'ultima", systemImage: "arrow.uturn.backward", action: indietro).tint(.primary) } }
                    ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { chiudi?() ?? esci() }.tint(.primary).accessibilityIdentifier("riepilogo-chiudi") }
                }
                .navigationTitle(titolo).navigationBarTitleDisplayMode(.inline)
            }
            .presentationBackground(Color(.systemBackground))
            .onAppear(perform: riempi)
            .alert("Eliminazione non riuscita", isPresented: Binding(get: { guaio != nil }, set: { if !$0 { guaio = nil } })) { Button("OK") {} } message: { Text(guaio ?? "") }
        }
    }

    private var altre: Int { sessione == nil || tutte ? 0 : libreria.cestino.filter { !lista.contains($0) }.count }

    private func riempi() {
        let s = sessione.map { v in v.filter { libreria.decisioni.scelta($0) == .elimina } }
        lista = s.map { s in tutte ? s + libreria.cestino.filter { !s.contains($0) } : s } ?? libreria.cestino
    }

    private var intestazione: some View {
        let n = libreria.conta(segnate), p = libreria.peso(segnate)
        return VStack(alignment: .leading, spacing: 2) {
            Text(segnate.isEmpty ? "Niente da eliminare" : Formati.byte(p.byte)).font(.largo(38, .heavy)).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
            Text(segnate.isEmpty ? "Le hai tenute tutte." : "\(Formati.elementi(foto: n.foto, video: n.video)). " + (segnate.count > 1 ? "Tocca quelle che vuoi salvare." : n.video == 1 ? "Toccalo per salvarlo." : "Toccala per salvarla.")).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 8).padding(.bottom, 16)
        .animation(.quieta, value: segnate.count)
    }

    private var piede: some View {
        let n = libreria.conta(segnate)
        return VStack(spacing: 8) {
            PulsanteGrande(segnate.isEmpty ? "Fine" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video))", ruolo: segnate.isEmpty ? nil : .destructive, lavora: lavora) {
                if segnate.isEmpty { chiudi?() ?? esci() } else { elimina() }
            }.accessibilityIdentifier("conferma-elimina")
            if !segnate.isEmpty { Text("\(segnate.count == 1 ? "Resta" : "Restano") 30 giorni in Eliminati di recente.").font(.footnote).foregroundStyle(.secondary) }
        }.padding(.horizontal, Misure.margine).padding(.vertical, 8)
    }

    private func elimina() {
        lavora = true
        Task {
            defer { lavora = false }
            do {
                guard let p = try await libreria.elimina(segnate) else { return }
                Vibra.riuscito()
                withAnimation(.quieta) { esito = p }
            } catch { guaio = error.localizedDescription }
        }
    }
}

/// Una foto nella griglia di quelle da eliminare: toccandola si salva, toccandola ancora ritorna.
struct Casella: View {
    var id: String
    var segnata: Bool
    var etichetta: String?
    /// Simbolo mostrato quando è segnata.
    var simbolo = "trash.fill"
    var colore = Color.red
    /// Nelle liste in cui si sceglie, ciò che non è segnato resta normale invece di sbiadire.
    var sbiadisce = true
    var azione: () -> Void
    @Environment(Libreria.self) private var libreria

    var body: some View {
        let v = libreria.voce(id)
        Button(action: azione) {
            Foto(id: id).aspectRatio(1, contentMode: .fit)
                // Uno screenshot bianco sulla pagina bianca non avrebbe bordi.
                .overlay { if v?.tratti.contains(.screenshot) == true { Rectangle().strokeBorder(Color(.separator), lineWidth: 0.5) } }
                // Senza un velo la scritta bianca sparisce sugli screenshot chiari.
                .overlay { if etichetta != nil || v?.video == true { LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .center, endPoint: .bottom) } }
                .overlay { if segnata, !sbiadisce { Color.black.opacity(0.28) } else if !segnata, sbiadisce { Color(.systemBackground).opacity(0.6) } }
                .overlay(alignment: .bottomLeading) {
                    if let t = etichetta ?? (v?.video == true ? Formati.durata(v!.durata) : nil) { Text(t).font(.caption.weight(.semibold)).monospacedDigit().sopraFoto().padding(7).lineLimit(1) }
                }
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if segnata { Image(systemName: simbolo).font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(colore, in: .circle) }
                        else if sbiadisce { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(.green, in: .circle) }
                        else { Circle().fill(.black.opacity(0.24)).overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }.frame(width: 24, height: 24).padding(1) }
                    }.padding(6)
                }
                .contentShape(.rect)
        }
        .buttonStyle(Premuta())
        .contextMenu {
            Button(segnata ? "Tieni" : "Seleziona", systemImage: segnata ? "checkmark" : "circle", action: azione)
        } preview: { Anteprima(id: id).environment(libreria) }
        .accessibilityLabel([v?.video == true ? "Video" : "Foto", v?.data?.giornoCompleto, v?.testoPeso, etichetta].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(sbiadisce ? (segnata ? "Da eliminare" : "Da tenere") : (segnata ? "Selezionata" : "Non selezionata"))
        .accessibilityIdentifier("casella")
    }
}

/// Tenendo premuto: la foto intera, con le sue proporzioni.
struct Anteprima: View {
    var id: String
    @Environment(Libreria.self) private var libreria
    var body: some View {
        let v = libreria.voce(id)
        let r = CGFloat(max(1, v?.larghezza ?? 3)) / CGFloat(max(1, v?.altezza ?? 4))
        Foto(id: id, riempi: false).frame(width: min(360, 560 * r), height: min(360, 560 * r) / r)
    }
}

/// Quanto hai recuperato, com'è messa ora la memoria e l'unico passo che iOS lascia a te.
struct Fatto: View {
    var pulizia: Libreria.Pulizia
    var chiudi: () -> Void
    @Environment(\.openURL) private var apri
    @State private var disco = Disco.noto

    private static let passi = ["In Foto apri Raccolte", "Scorri fino in fondo a Eliminati di recente", "Tocca Seleziona, poi i tre puntini, infine Elimina tutto"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 52)).symbolRenderingMode(.palette).foregroundStyle(.white, .green).padding(.leading, -3).accessibilityHidden(true)
                Text(Formati.byte(pulizia.byte)).font(.largo(54, .heavy)).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 18).accessibilityIdentifier("fatto")
                Text("\(Formati.elementi(foto: pulizia.foto, video: pulizia.video)) in Eliminati di recente").font(.title3).foregroundStyle(.secondary)
                // Con pochi megabyte le due cifre sarebbero uguali: il confronto si mostra solo quando dice qualcosa.
                if Formati.byte(disco.libero) != Formati.byte(disco.libero + pulizia.byte) {
                    BarraSpazio(parti: [(Color(.systemGray3), max(0, disco.totale - disco.libero - pulizia.byte)), (.libera, pulizia.byte)], totale: disco.totale).padding(.top, 28)
                    HStack(alignment: .top) {
                        cifra("Liberi adesso", disco.libero, nil)
                        Spacer()
                        cifra("Dopo averli svuotati", disco.libero + pulizia.byte, .libera)
                        Spacer()
                    }.padding(.top, 12)
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Per avere subito lo spazio").font(.headline)
                    ForEach(Array(Self.passi.enumerated()), id: \.offset) { i, p in
                        HStack(alignment: .firstTextBaseline, spacing: 14) { Text("\(i + 1)").font(.headline).foregroundStyle(.secondary).frame(width: 12); Text(p) }.accessibilityElement(children: .combine)
                    }
                    Text("Altrimenti iOS lo fa da solo fra 30 giorni.").font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: Misure.angolo, style: .continuous)).padding(.top, 32)
            }.padding(.horizontal, Misure.margine).padding(.top, 44).padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 10) {
                PulsanteGrande("Apri Foto") { if let u = URL(string: "photos-redirect://") { apri(u) } }
                PulsanteSecondario("Fine", azione: chiudi).accessibilityIdentifier("fatto-fine")
            }.padding(.horizontal, Misure.margine).padding(.vertical, 8)
        }
        .background(Color(.systemBackground))
        .task { disco = await Disco.aggiorna() }
    }

    private func cifra(_ t: String, _ b: Int64, _ c: Color?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) { if let c { Circle().fill(c).frame(width: 9, height: 9) }; Text(t).font(.footnote).foregroundStyle(.secondary) }
            Text(Formati.byte(b)).font(.headline)
        }.accessibilityElement(children: .combine)
    }
}
