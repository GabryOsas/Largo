import SwiftUI
import UserNotifications
import Nucleo

@main struct LargoApp: App {
    @State private var libreria: Libreria
    @State private var prefs = Preferenze.condivise
    @State private var guida = Navigatore()

    init() {
        // Se l'app è stata chiusa durante un lavoro restano file temporanei: un'app che libera spazio non deve occuparlo.
        let resti = (try? FileManager.default.contentsOfDirectory(at: .temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        if !resti.isEmpty { Task.detached(priority: .background) { for u in resti { try? FileManager.default.removeItem(at: u) } } }
        let l = Libreria()
        _libreria = State(initialValue: l)
        UNUserNotificationCenter.current().delegate = Notifiche.condivise
        Notturno.registra(l)
    }

    var body: some Scene {
        WindowGroup {
            Radice()
                .environment(libreria).environment(prefs).environment(guida)
                .preferredColorScheme(prefs.schema)
                .environment(\.locale, Locale(identifier: "it_IT"))
        }
    }
}

/// Cosa è aperto sopra le schede.
@MainActor @Observable final class Navigatore {
    enum Scheda: Hashable { case foto, spazio, ricordi, cerca }
    var scheda = Scheda.foto
    var mazzo: Mazzo?
    var riepilogo = false
    var impostazioni = false
    var obiettivo = false
    /// Il traguardo scelto: il mazzo si apre quando il foglio si è chiuso.
    var traguardo: Traguardo?
    /// Cresce quando si arriva da fuori (widget, notifica, Siri): chi ha qualcosa di aperto lo chiude.
    var richiamo = 0
    enum Traguardo: Hashable { case byte(Int64), tutto }

    /// Se si può liberare poco non c'è niente da scegliere: si comincia subito.
    func libera(_ l: Libreria) { if l.traguardi.isEmpty { mazzo = Mazzo(.obiettivo(.tutto), l) } else { obiettivo = true } }
}

private struct Radice: View {
    @Environment(Libreria.self) private var libreria
    @Environment(\.scenePhase) private var fase

    var body: some View {
        Group {
            switch libreria.permesso {
            case .daChiedere: Benvenuto()
            case .negato: SenzaPermesso()
            case .completo, .limitato: Principale()
            }
        }
        .task { await libreria.apri() }
        .task { _ = await Disco.aggiorna() }
        .onChange(of: fase) { _, f in
            if f == .background, libreria.permesso != .daChiedere { Notturno.programma() }
            guard f == .active else { return }
            let prima = libreria.permesso
            libreria.aggiornaPermesso()
            if prima != libreria.permesso { Task { await libreria.apri() } } else { libreria.riprendi() }
        }
    }
}

private struct Principale: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Namespace private var spazio

    private static var coperta: Bool { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).contains { $0.rootViewController?.presentedViewController != nil } }

    var body: some View {
        @Bindable var guida = guida
        TabView(selection: $guida.scheda) {
            Tab("Foto", systemImage: "photo.on.rectangle", value: Navigatore.Scheda.foto) { SchermataFoto(spazio: spazio) }
            Tab("Spazio", systemImage: "internaldrive", value: Navigatore.Scheda.spazio) { SchermataSpazio(spazio: spazio) }
            Tab("Ricordi", systemImage: "memories", value: Navigatore.Scheda.ricordi) { SchermataRicordi() }
            Tab("Cerca", systemImage: "magnifyingglass", value: Navigatore.Scheda.cerca, role: .search) { SchermataCerca() }
        }
        .tint(.blue)
        // La barra resta intera: ridotta a un cerchio copriva il testo e nascondeva dove andare.
        .tabBarMinimizeBehavior(.never)
        .tabViewBottomAccessory(isEnabled: !libreria.cestino.isEmpty) { BarraCestino() }
        .fullScreenCover(item: $guida.mazzo) { m in
            SchermataMazzo(mazzo: m).navigationTransition(.zoom(sourceID: m.sorgente, in: spazio))
        }
        .sheet(isPresented: $guida.riepilogo) { Riepilogo() }
        .sheet(isPresented: $guida.impostazioni) { SchermataImpostazioni() }
        .sheet(isPresented: $guida.obiettivo, onDismiss: {
            guard let t = guida.traguardo else { return }
            guida.traguardo = nil
            guida.mazzo = Mazzo(.obiettivo(t), libreria)
        }) { SchermataObiettivo() }
        .task(id: libreria.edizione) { await Promemoria.aggiorna(libreria) }
        .onOpenURL { u in
            guard let dove = u.host(), ["giorno", "libera"].contains(dove), dove != "giorno" || guida.mazzo?.origine != .giorno, dove != "libera" || !guida.obiettivo else { return }
            Task {
                guida.mazzo = nil; guida.riepilogo = false; guida.impostazioni = false; guida.obiettivo = false; guida.traguardo = nil; guida.richiamo += 1
                // Una schermata nuova si apre solo quando la precedente se n'è andata del tutto.
                for _ in 0..<30 where Self.coperta { try? await Task.sleep(for: .milliseconds(100)) }
                // È rimasto aperto un lavoro sui video: non si interrompe.
                guard !Self.coperta else { return }
                guida.scheda = dove == "giorno" ? .foto : .spazio
                // Dalla notifica l'app può partire da spenta: prima si legge la libreria.
                while !libreria.pronta { try? await Task.sleep(for: .milliseconds(60)) }
                guard dove == "libera" else { guida.mazzo = Mazzo(.giorno, libreria); return }
                // Senza niente da rivedere resta la schermata Spazio, che lo dice.
                if libreria.piano.massimo > 0 { guida.libera(libreria) }
            }
        }
    }
}

/// Sempre a portata di mano sopra le schede, come il brano in ascolto in Musica.
private struct BarraCestino: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida

    var body: some View {
        let n = libreria.conta(libreria.cestino), p = libreria.peso(libreria.cestino)
        Button { guida.riepilogo = true } label: {
            HStack(spacing: 12) {
                HStack(spacing: -12) {
                    ForEach(Array(libreria.cestino.suffix(3)), id: \.self) { id in
                        Foto(id: id).frame(width: 30, height: 30).clipShape(.rect(cornerRadius: 8, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.background, lineWidth: 1.5) }
                    }
                }
                Text("\(Formati.elementi(foto: n.foto, video: n.video)), \(Formati.byte(p.byte))").font(.subheadline.weight(.semibold)).contentTransition(.numericText())
                Spacer(minLength: 0)
                Text("Rivedi").font(.subheadline.weight(.semibold)).foregroundStyle(.red)
            }
            .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 14).frame(maxHeight: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Formati.elementi(foto: n.foto, video: n.video)) da eliminare. Rivedi")
        .accessibilityIdentifier("cestino")
    }
}

// MARK: Ingresso

private struct Benvenuto: View {
    @Environment(Libreria.self) private var libreria
    @State private var chiede = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Image("Marchio").resizable().scaledToFit().frame(width: 104, height: 104).clipShape(.rect(cornerRadius: 24)).accessibilityHidden(true)
            Text("Fai largo.").font(.largo(44, .heavy)).padding(.top, 28)
            Text("Scorri le foto: a destra le tieni, a sinistra le elimini.").font(.title3).foregroundStyle(.secondary).padding(.top, 8)
            VStack(alignment: .leading, spacing: 18) {
                riga("Niente si cancella da solo", "Rivedi sempre la lista prima, e iOS ti chiede conferma.")
                riga("Resta tutto sull'iPhone", "L'analisi delle foto avviene qui. Nessun account e nessun server.")
            }.padding(.top, 36)
            Spacer()
            PulsanteGrande("Continua", lavora: chiede) { chiede = true; Task { await libreria.chiediPermesso(); chiede = false } }
                .accessibilityIdentifier("continua")
            Text("Scegli \"Consenti accesso completo\", altrimenti l'app vede solo alcune foto.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 12)
        }
        .padding(.horizontal, 28).padding(.bottom, 12)
    }

    private func riga(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(s).font(.subheadline).foregroundStyle(.secondary) }
    }
}

private struct SenzaPermesso: View {
    @Environment(\.openURL) private var apri
    var body: some View {
        ContentUnavailableView {
            Label("Largo non vede le tue foto", systemImage: "photo.badge.exclamationmark")
        } description: {
            Text("In Impostazioni tocca Foto e scegli Accesso completo.")
        } actions: {
            Button("Apri Impostazioni") { if let u = URL(string: UIApplication.openSettingsURLString) { apri(u) } }.buttonStyle(.glassProminent).controlSize(.large)
        }
    }
}
