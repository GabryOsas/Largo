import Foundation

/// Foto manda la stessa immagine più volte, prima sfocata e poi buona. Sullo schermo si cambia solo in meglio: una foto già nitida non torna mai sfocata.
public struct Nitidezza: Sendable, Equatable {
    public var pixel: Int
    /// Una versione di passaggio, sfocata.
    public var provvisoria: Bool
    public init(pixel: Int, provvisoria: Bool) { self.pixel = pixel; self.provvisoria = provvisoria }

    /// Vero se conviene metterla al posto di quella che si vede. `ritoccata`: nel frattempo la foto è stata modificata, quindi quella che si vede non vale più.
    public func batte(_ vista: Nitidezza?, ritoccata: Bool = false) -> Bool {
        guard let vista else { return true }
        if provvisoria { return false }
        return ritoccata || vista.provvisoria || pixel > vista.pixel
    }

    /// Vero se quella che si vede basta per la misura chiesta: non serve richiederla.
    public func basta(per pixel: Int) -> Bool { !provvisoria && Double(self.pixel) >= Double(pixel) * 0.9 }
}
