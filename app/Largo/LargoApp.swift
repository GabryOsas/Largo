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
    var riepilogo = false
    var impostazioni = false
    var obiettivo = false
    /// Il traguardo scelto: il mazzo si apre quando il foglio si è chiuso.
    var traguardo: Traguardo?
    /// Dentro una pagina la barra in fondo lascia il posto ai comandi di quella pagina.
    var dentro = false
    /// C'è qualcosa aperto sopra le schede.
    var coperta: Bool { mazzo != nil || riepilogo || obiettivo }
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
            if !guida.dentro {
                VStack(spacing: 0) {
                    if !libreria.cestino.isEmpty { BarraCestino().transition(.move(edge: .bottom)) }
                    BarraSchede()
                }.transition(.move(edge: .bottom))
            }
        }
        .background(Color.carta.ignoresSafeArea())
        .animation(fermo ? nil : .gesto, value: guida.dentro).animation(fermo ? nil : .spinta, value: libreria.cestino.isEmpty)
        .fullScreenCover(item: $guida.mazzo) { m in
            SchermataMazzo(mazzo: m).navigationTransition(.zoom(sourceID: m.sorgente, in: spazio))
        }
        .fullScreenCover(isPresented: $guida.riepilogo) { Riepilogo() }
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
                guida.mazzo = nil; guida.riepilogo = false; guida.impostazioni = false; guida.obiettivo = false; guida.traguardo = nil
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

/// Due parole: quella aperta è larga, l'altra si stringe.
private struct BarraSchede: View {
    @Environment(Navigatore.self) private var guida
    @Environment(\.accessibilityReduceMotion) private var fermo

    var body: some View {
        let foto = guida.scheda == .foto, larga = Misure.larghezza * 0.68
        HStack(spacing: 0) {
            parola("Foto", .foto, larga: foto ? larga : Misure.larghezza - larga, a: .leading)
            parola("Spazio", .spazio, larga: foto ? Misure.larghezza - larga : larga, a: .trailing)
        }.background(Color.lastra)
    }

    private func parola(_ t: String, _ s: Navigatore.Scheda, larga: CGFloat, a lato: HorizontalAlignment) -> some View {
        let si = guida.scheda == s, massima = Lettere.estremi(t.uppercased()).larga * Misure.lettereBarra
        return Button { withAnimation(fermo ? nil : .spinta) { guida.scheda = s } } label: {
            Parola(t).fill(Color.sullaLastra).frame(width: min(larga - 24, massima), height: Misure.lettereBarra).opacity(si ? 1 : 0.5)
                .padding(lato == .leading ? .leading : .trailing, Misure.margine).frame(width: larga, height: Misure.barra, alignment: lato == .leading ? .leading : .trailing).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(t).accessibilityAddTraits(si ? .isSelected : []).accessibilityIdentifier("scheda-\(t)")
    }
}

/// Sempre a portata di mano sopra le schede: quanto pesa quello che hai segnato, e le ultime foto scelte.
private struct BarraCestino: View {
    @Environment(Libreria.self) private var libreria
    @Environment(Navigatore.self) private var guida

    var body: some View {
        let n = libreria.conta(libreria.cestino), p = libreria.peso(libreria.cestino)
        Button { guida.riepilogo = true } label: {
            HStack(spacing: 14) {
                Parola(Formati.byte(p.byte)).fill(.white).frame(width: 112, height: 22)
                VStack(alignment: .leading, spacing: 0) { Text("\(Formati.numero(libreria.cestino.count)) da eliminare").contentTransition(.numericText()); Text("Rivedi").fontWeight(.bold) }.font(.footnote.weight(.medium)).foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .lineLimit(1).minimumScaleFactor(0.8).padding(.leading, Misure.margine).frame(height: Misure.barra)
            .overlay(alignment: .trailing) { HStack(spacing: 0) { ForEach(Array(libreria.cestino.suffix(2)), id: \.self) { Foto(id: $0).frame(width: Misure.barra, height: Misure.barra) } } }
            .contentShape(.rect)
        }
        .buttonStyle(Premuta()).background(Color.via).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel("\(Formati.elementi(foto: n.foto, video: n.video)) da eliminare, \(Formati.byte(p.byte)). Rivedi")
        .accessibilityIdentifier("cestino")
    }
}

// MARK: Ingresso

/// Entrando, il nome dell'app fa quello che dice: si allarga e spinge fuori la roba.
private struct Benvenuto: View {
    @Environment(Libreria.self) private var libreria
    @Environment(\.accessibilityReduceMotion) private var fermo
    @State private var chiede = false
    @State private var largo = false

    var body: some View {
        let w = largo ? Misure.piena : Misure.stretta
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 240)
                .overlay(alignment: .topLeading) { Image("Valigie").foregroundStyle(Color.inchiostro).frame(height: 240).clipped().offset(x: Misure.margine * 2 + w).accessibilityHidden(true) }
                .overlay(alignment: .bottomLeading) { Scritta(testo: "Largo", larga: w, alta: Misure.lettereGrandi).padding(.leading, Misure.margine).padding(.bottom, 16) }
                .clipped()
            VStack(alignment: .leading, spacing: 22) {
                Text("Scorri le foto: a destra le tieni, a sinistra le elimini.").font(.title3.weight(.semibold))
                riga("Niente si cancella da solo", "Rivedi sempre la lista prima, e iOS ti chiede conferma.")
                riga("Le foto restano sull'iPhone", "Largo le guarda qui, senza mandarle a nessuno.")
            }.padding(.horizontal, Misure.margine).padding(.top, 24)
            Spacer(minLength: 0)
            Text("Scegli \"Consenti accesso completo\", altrimenti l'app vede solo alcune foto.").didascalia().padding(.horizontal, Misure.margine).padding(.bottom, 12)
            Lastra("Continua", lavora: chiede) { chiede = true; Task { await libreria.chiediPermesso(); chiede = false } }.accessibilityIdentifier("continua")
        }
        .foregroundStyle(Color.inchiostro).background(Color.carta.ignoresSafeArea())
        .task { try? await Task.sleep(for: .milliseconds(700)); withAnimation(fermo ? nil : .spring(response: 0.7, dampingFraction: 0.8)) { largo = true } }
    }

    private func riga(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(s).font(.subheadline) }.accessibilityElement(children: .combine)
    }
}

private struct SenzaPermesso: View {
    @Environment(\.openURL) private var apri
    var body: some View {
        VStack(spacing: 0) {
            Libero("Non vedo", "Largo non vede le tue foto. In Impostazioni tocca Foto e scegli Accesso completo.").padding(.top, 60)
            Spacer()
            Lastra("Apri Impostazioni") { if let u = URL(string: UIApplication.openSettingsURLString) { apri(u) } }
        }.background(Color.carta.ignoresSafeArea())
    }
}
