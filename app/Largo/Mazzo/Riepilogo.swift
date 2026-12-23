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
                .safeAreaBar(edge: .bottom) { piede }
                .toolbar {
                    if let indietro { ToolbarItem(placement: .topBarLeading) { Button("Annulla l'ultima", systemImage: "arrow.uturn.backward", action: indietro) } }
                    ToolbarItem(placement: .topBarTrailing) { Button("Chiudi", systemImage: "xmark") { chiudi?() ?? esci() }.accessibilityIdentifier("riepilogo-chiudi") }
                }
                .toolbarTitleDisplayMode(.inline)
            }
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
        return VStack(alignment: .leading, spacing: 4) {
            Text(titolo).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(segnate.isEmpty ? "Niente da eliminare" : Peso.testo(p.byte, esatto: p.esatto)).font(.largo(38, .heavy)).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
            Text(segnate.isEmpty ? "Le hai tenute tutte." : "\(Formati.elementi(foto: n.foto, video: n.video)). Tocca quelle che vuoi salvare.").foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Misure.margine).padding(.top, 4).padding(.bottom, 18)
        .animation(.quieta, value: segnate.count)
    }

    private var piede: some View {
        let n = libreria.conta(segnate)
        return VStack(spacing: 8) {
            PulsanteGrande(segnate.isEmpty ? "Fine" : "Elimina \(Formati.elementi(foto: n.foto, video: n.video))", ruolo: segnate.isEmpty ? nil : .destructive, lavora: lavora) {
                if segnate.isEmpty { chiudi?() ?? esci() } else { elimina() }
            }.accessibilityIdentifier("conferma-elimina")
            if !segnate.isEmpty { Text("Per 30 giorni le ritrovi in Eliminati di recente.").font(.footnote).foregroundStyle(.secondary) }
        }.padding(.horizontal, Misure.margine).padding(.vertical, 10)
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
                .opacity(segnata || !sbiadisce ? 1 : 0.3)
                .overlay { if segnata, !sbiadisce { Color.black.opacity(0.28) } }
                .overlay(alignment: .bottomLeading) {
                    if let t = etichetta ?? (v?.video == true ? Formati.durata(v!.durata) : nil) { Text(t).font(.caption.weight(.semibold)).monospacedDigit().sopraFoto().padding(7).lineLimit(1) }
                }
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if segnata { Image(systemName: simbolo).font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(colore, in: .circle) }
                        else if sbiadisce { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(.green, in: .circle) }
                        else { Circle().strokeBorder(.white, lineWidth: 1.5).frame(width: 24, height: 24).shadow(color: .black.opacity(0.4), radius: 3).padding(1) }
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

/// Quanto hai recuperato e l'unico passo che iOS lascia a te.
struct Fatto: View {
    var pulizia: Libreria.Pulizia
    var chiudi: () -> Void
    @Environment(Preferenze.self) private var prefs
    @Environment(\.openURL) private var apri

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Text(Formati.byte(pulizia.byte)).font(.largo(64, .black)).lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("fatto")
            Text("\(Formati.elementi(foto: pulizia.foto, video: pulizia.video)) in Eliminati di recente").font(.title3.weight(.medium)).padding(.top, 2)
            Text("Da quando usi Largo: \(Formati.elementi(foto: prefs.totali.foto, video: prefs.totali.video)), \(Formati.byte(prefs.totali.liberati)).").foregroundStyle(.secondary).padding(.top, 6)
            Spacer()
            Text("Per avere subito lo spazio").font(.headline)
            Text("iOS conserva tutto per 30 giorni e solo tu puoi svuotare la cartella. In Foto apri Raccolte, scorri fino in fondo a Eliminati di recente, tocca Seleziona, poi il pulsante con i tre puntini ed Elimina tutto.")
                .foregroundStyle(.secondary).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                PulsanteGrande("Apri Foto") { if let u = URL(string: "photos-redirect://") { apri(u) } }
                Button("Fine", action: chiudi).font(.headline).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect).buttonStyle(.plain).accessibilityIdentifier("fatto-fine")
            }.padding(.top, 24)
        }
        .padding(.horizontal, 28).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color(.systemBackground))
    }
}
