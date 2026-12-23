import SwiftUI
import UserNotifications
import Nucleo

@main struct LargoApp: App {
    @State private var libreria = Libreria()
    @State private var prefs = Preferenze.condivise
    @State private var guida = Navigatore()

    init() { UNUserNotificationCenter.current().delegate = Notifiche.condivise }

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
    enum Scheda: Hashable { case foto, spazio, ricordi, strumenti }
    var scheda = Scheda.foto
    var mazzo: Mazzo?
    var riepilogo = false
    var impostazioni = false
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
        .onChange(of: fase) { _, f in
            guard f == .active else { return }
            let prima = libreria.permesso
            libreria.aggiornaPermesso()
            if prima != libreria.permesso { Task { await libreria.apri() } } else { libreria.programmaRicalcolo() }
        }
    }
}

private struct Principale: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.colorScheme) private var aspetto
    @Namespace private var spazio

    var body: some View {
        @Bindable var guida = guida
        TabView(selection: $guida.scheda) {
            Tab("Foto", systemImage: "photo.on.rectangle.angled", value: Navigatore.Scheda.foto) { SchermataFoto(spazio: spazio) }
            Tab("Spazio", systemImage: "chart.bar.fill", value: Navigatore.Scheda.spazio) { SchermataSpazio() }
            Tab("Ricordi", systemImage: "sparkles.rectangle.stack", value: Navigatore.Scheda.ricordi) { SchermataRicordi() }
            Tab("Strumenti", systemImage: "slider.horizontal.3", value: Navigatore.Scheda.strumenti) { SchermataStrumenti() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        // La barra risolve il colore per conto suo e può scegliere la variante sbagliata: qui è deciso.
        .tint(aspetto == .dark ? .white : .black)
        .tabViewBottomAccessory(isEnabled: !libreria.cestino.isEmpty) { BarraCestino() }
        .fullScreenCover(item: $guida.mazzo) { m in
            SchermataMazzo(mazzo: m).navigationTransition(.zoom(sourceID: m.sorgente, in: spazio))
        }
        .sheet(isPresented: $guida.riepilogo) { Riepilogo() }
        .sheet(isPresented: $guida.impostazioni) { SchermataImpostazioni() }
        .task(id: libreria.edizione) { await Promemoria.aggiorna(libreria) }
        .onOpenURL { u in
            guard u.host() == "giorno", guida.mazzo?.origine != .giorno else { return }
            Task {
                let coperta = guida.mazzo != nil || guida.riepilogo || guida.impostazioni
                guida.mazzo = nil; guida.riepilogo = false; guida.impostazioni = false; guida.scheda = .foto
                if coperta { try? await Task.sleep(for: .milliseconds(600)) }
                // Dalla notifica l'app può partire da spenta: prima si legge la libreria.
                while !libreria.pronta { try? await Task.sleep(for: .milliseconds(60)) }
                guida.mazzo = Mazzo(.giorno, libreria)
            }
        }
    }
}

/// Sempre a portata di mano sopra le schede, come il brano in ascolto in Musica.
private struct BarraCestino: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida
    @Environment(\.tabViewBottomAccessoryPlacement) private var posto

    var body: some View {
        let n = libreria.conta(libreria.cestino), p = libreria.peso(libreria.cestino)
        Button { guida.riepilogo = true } label: {
            HStack(spacing: 12) {
                HStack(spacing: -14) {
                    ForEach(Array(libreria.cestino.suffix(posto == .inline ? 1 : 3)), id: \.self) { id in
                        Foto(id: id).frame(width: 30, height: 30).clipShape(.rect(cornerRadius: 8)).overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.background, lineWidth: 1.5) }
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(Formati.elementi(foto: n.foto, video: n.video)).font(.subheadline.weight(.semibold)).contentTransition(.numericText())
                    if posto != .inline { Text(Peso.testo(p.byte, esatto: p.esatto)).font(.caption).opacity(0.8).contentTransition(.numericText()) }
                }
                Spacer(minLength: 0)
                Text("Rivedi").font(.subheadline.weight(.semibold)).foregroundStyle(.red)
            }
            .lineLimit(1).padding(.horizontal, 14).frame(maxHeight: .infinity).contentShape(.rect)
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
            Text("Fai largo.").font(.largo(46, .heavy)).padding(.top, 28)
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
