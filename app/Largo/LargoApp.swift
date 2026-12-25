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
        #if DEBUG
        // Nelle prove il filo dell'interfaccia segna di essere vivo: se tace, strumenti/simulatore.sh fotografa cosa lo tiene fermo.
        RunLoop.main.add(Timer(timeInterval: 1, repeats: true) { _ in try? Data().write(to: URL(fileURLWithPath: "/tmp/largo-battito")) }, forMode: .common)
        #endif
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
    enum Scheda: Hashable { case foto, spazio }
    var scheda = Scheda.foto
    var mazzo: Mazzo?
    var riepilogo: Rivedere?
    var impostazioni = false
    var obiettivo = false
    /// Il traguardo scelto: il mazzo si apre quando il foglio si è chiuso.
    var traguardo: Traguardo?
    /// Dentro una pagina la barra in fondo lascia il posto ai comandi di quella pagina.
    var dentro = false
    /// C'è qualcosa aperto sopra le schede.
    var coperta: Bool { mazzo != nil || riepilogo != nil || obiettivo }
    enum Traguardo: Hashable, Codable { case byte(Int64), tutto }
    /// Una notifica o il widget hanno chiesto una pagina precisa: vince su quella lasciata aperta.
    @ObservationIgnored var chiamata = false
    @ObservationIgnored var ripresa = false

    /// Se si può liberare poco non c'è niente da scegliere: si comincia subito.
    func libera(_ l: Libreria) { if l.traguardi.isEmpty { mazzo = Mazzo(.obiettivo(.tutto), l) } else { obiettivo = true } }
}

/// Che cosa rivedere prima di eliminare: tutto quello che hai segnato, oppure solo le foto date.
struct Rivedere: Identifiable { let id = UUID(); var ids: [String]? }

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
    @Environment(\.accessibilityReduceMotion) private var fermo
    @Namespace private var spazio

    private static var coperta: Bool { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).contains { $0.rootViewController?.presentedViewController != nil } }

    var body: some View {
        @Bindable var guida = guida
        ZStack(alignment: .bottom) {
            // Le due pagine stanno una accanto all'altra: scegliendo una parola, la sua pagina spinge via l'altra.
            HStack(spacing: 0) {
                SchermataFoto(spazio: spazio).frame(width: Misure.larghezza).accessibilityHidden(guida.scheda != .foto)
                SchermataSpazio(spazio: spazio).frame(width: Misure.larghezza).accessibilityHidden(guida.scheda != .spazio)
            }
            .frame(width: Misure.larghezza, alignment: .leading).offset(x: guida.scheda == .foto ? 0 : -Misure.larghezza)
            // Si muove solo quello che sta in fondo: se l'animazione valesse per tutto, all'avvio anche le righe delle pagine scivolerebbero una sull'altra.
            ZStack(alignment: .bottom) {
                if !guida.dentro {
                    Piede {
                        if !libreria.cestino.isEmpty { BarraCestino().transition(.move(edge: .bottom)) }
                        BarraSchede().zIndex(1)
                    }.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(fermo ? nil : .gesto, value: guida.dentro).animation(fermo ? nil : .spinta, value: libreria.cestino.isEmpty)
        }
        .background(Color.carta.ignoresSafeArea())
        .fullScreenCover(item: $guida.mazzo) { m in
            SchermataMazzo(mazzo: m).navigationTransition(.zoom(sourceID: m.sorgente, in: spazio))
        }
        .fullScreenCover(item: $guida.riepilogo) { Riepilogo(sessione: $0.ids) }
        .fullScreenCover(isPresented: $guida.impostazioni) { SchermataImpostazioni() }
        .foglio(aperto: $guida.obiettivo, id: "obiettivo-chiudi", poi: {
            guard let t = guida.traguardo else { return }
            guida.traguardo = nil
            guida.mazzo = Mazzo(.obiettivo(t), libreria)
        }) { SchermataObiettivo() }
        .task(id: libreria.edizione) { await Promemoria.aggiorna(libreria) }
        .task { await riprendi() }
        // Chiuso il mazzo non c'è più niente da riprendere.
        .onChange(of: guida.mazzo?.id) { _, m in if m == nil { Ripresa.togli() } }
        .onOpenURL { u in
            guard let dove = u.host(), ["giorno", "libera"].contains(dove), dove != "giorno" || guida.mazzo?.origine != .giorno, dove != "libera" || !guida.obiettivo else { return }
            guida.chiamata = true
            Task {
                guida.mazzo = nil; guida.riepilogo = nil; guida.impostazioni = false; guida.obiettivo = false; guida.traguardo = nil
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

    /// iOS può chiudere l'app mentre sei altrove. Se c'era un mazzo aperto si riapre dov'eri, senza chiedere niente.
    private func riprendi() async {
        guard !guida.ripresa else { return }
        guida.ripresa = true
        guard let r = Ripresa.leggi() else { return }
        while !libreria.pronta { try? await Task.sleep(for: .milliseconds(60)); if Task.isCancelled { return } }
        guard !guida.chiamata, !guida.coperta, !guida.impostazioni, !guida.dentro else { return }
        let m = Mazzo(r.origine, libreria, ripresa: r)
        guard !m.pronto || !m.finito else { Ripresa.togli(); return }
        // Compare già al suo posto: l'animazione di apertura racconterebbe un gesto che non hai fatto.
        var senza = Transaction(); senza.disablesAnimations = true
        withTransaction(senza) { guida.mazzo = m }
    }
}

/// Le due parti dell'app, due lastre che si toccano. Quella aperta è d'inchiostro e si prende più posto: scegliendo l'altra il confine si sposta.
private struct BarraSchede: View {
    @Environment(Navigatore.self) private var guida
    @Environment(\.accessibilityReduceMotion) private var fermo

    var body: some View {
        HStack(spacing: 0) { parola("Foto", .foto); parola("Spazio", .spazio) }.frame(height: Misure.barra, alignment: .top)
    }

    private func parola(_ t: String, _ s: Navigatore.Scheda) -> some View {
        let si = guida.scheda == s, larga = (Misure.larghezza * (si ? 0.62 : 0.38)).rounded()
        return Button { withAnimation(fermo ? nil : .spinta) { guida.scheda = s } } label: {
            Parola(t).fill(si ? Color.sullaLastra : .sullaLastraDue).frame(width: larga - Misure.margine * 2, height: Misure.scheda).padding(.horizontal, Misure.margine).padding(.top, 14)
                .frame(width: larga, height: Misure.barra + Misure.sotto, alignment: .topLeading).background(si ? Color.lastra : .lastraDue).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(t).accessibilityAddTraits(si ? .isSelected : []).accessibilityIdentifier("scheda-\(t)").frame(width: larga, height: Misure.barra, alignment: .top)
    }
}

/// Sempre a portata di mano sopra le schede: quante ne hai segnate, quanto pesano, e il modo per rivederle prima di eliminarle.
private struct BarraCestino: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida

    var body: some View {
        let n = libreria.conta(libreria.cestino), p = libreria.peso(libreria.cestino), peso = Peso.testo(p.byte, esatto: p.esatto), t = "Rivedi \(Formati.numero(libreria.cestino.count))", alta: CGFloat = 26
        Button { guida.riepilogo = Rivedere() } label: {
            HStack(spacing: 12) {
                Parola(t).fill(Color.alba).frame(width: min(Misure.piena * 0.56, Lettere.larga(Lettere.maiuscole(t), 100) * alta), height: alta)
                Spacer(minLength: 0)
                Text("\(peso) da eliminare").font(.subheadline.weight(.bold)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.75)
                Image(systemName: "chevron.right").font(.footnote.weight(.heavy))
            }
            .foregroundStyle(.white).padding(.horizontal, Misure.margine).frame(width: Misure.larghezza, height: Misure.fasciaCestino).background(Color.via).contentShape(.rect)
        }
        .buttonStyle(Premuta()).dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel("\(Formati.elementi(foto: n.foto, video: n.video)) da eliminare, \(peso). Rivedi")
        .accessibilityIdentifier("cestino")
    }
}

// MARK: Ingresso

/// Entrando, il nome dell'app fa quello che dice: si allarga fino al bordo. Sotto c'è scritto come si usa e che cosa non fa.
private struct Benvenuto: View {
    @Environment(Libreria.self) private var libreria
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var chiede = false
    @State private var largo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let m = Piena.misura("Largo", alta: 84, entro: Misure.piena)
                    Parola("Largo").fill(Color.inchiostro).frame(width: largo ? m.width : m.width * 0.3, height: m.height).accessibilityElement().accessibilityLabel("Largo").accessibilityAddTraits(.isHeader)
                    Text("Libera spazio sull'iPhone, una foto alla volta.").font(.title3.weight(.bold)).padding(.top, 16).padding(.bottom, 14)
                    Filo()
                    riga("A sinistra elimini, a destra tieni", "Scorri le foto con il dito, oppure usa i due comandi in fondo.")
                    riga("Niente si cancella da solo", "Prima rivedi la lista, poi iOS ti chiede conferma.")
                    riga("Le foto restano sull'iPhone", "Largo le guarda qui, senza mandarle a nessuno.")
                }.padding(.horizontal, Misure.margine).padding(.top, 44)
            }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            Text("Alla prossima domanda scegli \"Consenti accesso completo\", altrimenti Largo vede solo alcune foto.").didascalia().fixedSize(horizontal: false, vertical: true).padding(.horizontal, Misure.margine).padding(.vertical, 14)
            Lastre(Lastra("Continua", id: "continua", lavora: chiede) { chiede = true; Task { await libreria.chiediPermesso(); chiede = false } })
        }
        .foregroundStyle(Color.inchiostro).background(Color.carta.ignoresSafeArea())
        .task { try? await Task.sleep(for: .milliseconds(500)); withAnimation(fermo ? nil : .spring(response: 0.7, dampingFraction: 0.8)) { largo = true } }
    }

    private func riga(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(t).font(.headline.weight(.bold)); Text(s).font(.subheadline).foregroundStyle(Color.inchiostro.opacity(0.78)) }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 15).overlay(alignment: .bottom) { Filo() }.accessibilityElement(children: .combine)
    }
}

private struct SenzaPermesso: View {
    @Environment(\.openURL) private var apri
    var body: some View {
        VStack(spacing: 0) {
            Libero("Senza foto", "Largo non può vederle. In Impostazioni tocca Foto e scegli Accesso completo, poi torna qui.").padding(.top, 44)
            Spacer()
            Lastre(Lastra("Impostazioni", sotto: "tocca Foto, poi Accesso completo", detto: "Apri Impostazioni") { if let u = URL(string: UIApplication.openSettingsURLString) { apri(u) } })
        }.background(Color.carta.ignoresSafeArea())
    }
}
