import AppIntents
import UIKit

/// I due comandi che servono anche fuori dall'app: con Siri, in Spotlight, in Comandi Rapidi e sul tasto Azione.
struct ApriGiorno: AppIntent {
    static let title: LocalizedStringResource = "In questo giorno"
    static let description = IntentDescription("Scorri le foto scattate oggi negli anni passati.")
    static let supportedModes: IntentModes = .foreground
    @MainActor func perform() async throws -> some IntentResult {
        await UIApplication.shared.open(URL(string: "largo://giorno")!)
        return .result()
    }
}

struct ApriSpazio: AppIntent {
    static let title: LocalizedStringResource = "Libera spazio"
    static let description = IntentDescription("Scegli quanto spazio liberare e scorri solo quello che serve.")
    static let supportedModes: IntentModes = .foreground
    @MainActor func perform() async throws -> some IntentResult {
        await UIApplication.shared.open(URL(string: "largo://libera")!)
        return .result()
    }
}

struct Scorciatoie: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ApriSpazio(), phrases: ["Libera spazio con \(.applicationName)", "Fai spazio con \(.applicationName)"], shortTitle: "Libera spazio", systemImageName: "internaldrive")
        AppShortcut(intent: ApriGiorno(), phrases: ["Mostra i ricordi di oggi con \(.applicationName)", "In questo giorno su \(.applicationName)"], shortTitle: "In questo giorno", systemImageName: "calendar")
    }
}
