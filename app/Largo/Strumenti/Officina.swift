import PhotosUI
import SwiftUI
import Nucleo

/// Strumenti per i video: si sceglie dal selettore di iOS, poi si apre la schermata giusta.
@MainActor @Observable final class Officina {
    enum Attrezzo: String { case comprimi, taglia }
    struct Lavoro: Identifiable { let id = UUID(); var attrezzo: Attrezzo; var video: [String] }
    var attrezzo = Attrezzo.comprimi
    var aperta = false
    var presi: [PhotosPickerItem] = []
    var lavoro: Lavoro?
    var fuori = false
    func scegli(_ a: Attrezzo) { attrezzo = a; aperta = true }
}

extension View {
    func officina(_ o: Officina) -> some View { modifier(ConOfficina(officina: o)) }
}

private struct ConOfficina: ViewModifier {
    @Bindable var officina: Officina
    @Environment(Libreria.self) private var libreria

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $officina.aperta, selection: $officina.presi, maxSelectionCount: officina.attrezzo == .comprimi ? nil : 1, matching: .videos, photoLibrary: .shared())
            .onChange(of: officina.presi) { _, p in
                guard !p.isEmpty else { return }
                let ids = p.compactMap(\.itemIdentifier).filter { libreria.asset[$0] != nil }, a = officina.attrezzo
                officina.presi = []
                guard !ids.isEmpty else { officina.fuori = true; return }
                // Il selettore deve prima chiudersi, altrimenti la schermata successiva non si apre.
                Task { try? await Task.sleep(for: .milliseconds(450)); officina.lavoro = .init(attrezzo: a, video: ids) }
            }
            .alert("Largo non può aprirlo", isPresented: $officina.fuori) { Button("OK") {} } message: { Text("Non è nella tua libreria: forse sta in un album condiviso, oppure Largo vede solo alcune foto.") }
            .fullScreenCover(item: $officina.lavoro) { l in
                Group { switch l.attrezzo { case .comprimi: SchermataComprimi(ids: l.video); case .taglia: SchermataTaglia(id: l.video[0]) } }
                    .presentationBackground(Color(.systemBackground))
            }
    }
}
