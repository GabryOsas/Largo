import FoundationModels
import Nucleo

/// Quando le parole scritte non trovano niente, il modello linguistico dell'iPhone propone che cosa si vedrebbe in quelle foto.
/// Lavora sul telefono e solo se Apple Intelligence è attiva; altrimenti la ricerca resta quella normale.
enum Interprete {
    @Generable struct Idee {
        @Guide(description: "Cose concrete che si vedrebbero in quelle foto, in italiano, una parola ciascuna, al singolare", .count(1...5))
        var cose: [String]
    }

    static func idee(per domanda: String) async -> [String] {
        guard case .available = SystemLanguageModel.default.availability else { return [] }
        let s = LanguageModelSession(instructions: "Aiuti a trovare fotografie. Ricevi quello che una persona ha scritto nel campo di ricerca della sua libreria e rispondi con oggetti, animali, cibi o ambienti visibili.")
        guard let r = try? await s.respond(to: "Ricerca: \(domanda.prefix(120))", generating: Idee.self) else { return [] }
        // Valgono solo le parole che corrispondono ad argomenti riconosciuti davvero.
        return r.content.cose.filter { !Vocabolario.temi(per: $0).isEmpty }
    }
}
