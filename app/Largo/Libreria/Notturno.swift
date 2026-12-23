import BackgroundTasks
import Foundation

/// Di notte, con il telefono in carica, iOS lascia all'app qualche minuto: basta per guardare le foto nuove senza aspettare che la apri.
@MainActor enum Notturno {
    static let nome = "com.gabryosas.largo.analisi"

    /// Va chiamato prima che l'app finisca di avviarsi.
    static func registra(_ libreria: Libreria) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: nome, using: .main) { t in
            MainActor.assumeIsolated {
                let lavoro = Task {
                    await libreria.apri()
                    while libreria.scansione.fase != .finita, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
                    t.setTaskCompleted(success: libreria.scansione.fase == .finita)
                    if libreria.scansione.fase != .finita { programma() }
                }
                // iOS riprende le risorse: quello che è già stato guardato è salvato, si continua la prossima volta.
                t.expirationHandler = { lavoro.cancel(); Task { @MainActor in libreria.fermaAnalisi() } }
            }
        }
    }

    /// Una richiesta nuova sostituisce quella precedente.
    static func programma() {
        let r = BGProcessingTaskRequest(identifier: nome)
        r.requiresExternalPower = true
        // La richiesta aspetta la risposta di iOS: fuori dal filo dell'interfaccia.
        Task.detached(priority: .utility) { try? BGTaskScheduler.shared.submit(r) }
    }
}
