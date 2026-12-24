import Testing
@testable import Nucleo

@Suite struct ProveNitidezza {
    private let sfocata = Nitidezza(pixel: 10_000, provvisoria: true), buona = Nitidezza(pixel: 900_000, provvisoria: false), piccola = Nitidezza(pixel: 40_000, provvisoria: false)

    /// Il difetto visto sul telefono: la foto compariva, tornava sfocata per un istante e poi di nuovo nitida.
    @Test func unaFotoNitidaNonTornaSfocata() {
        var vista: Nitidezza?, cambi = 0
        for n in [sfocata, buona, sfocata, buona, sfocata, piccola, buona] where n.batte(vista) { vista = n; cambi += 1 }
        #expect(vista == buona); #expect(cambi == 2)
    }
    @Test func laPrimaSiVedeSubito() { #expect(sfocata.batte(nil)); #expect(piccola.batte(nil)) }
    @Test func piccolaPoiGrande() { #expect(buona.batte(piccola)); #expect(!piccola.batte(buona)); #expect(!buona.batte(buona)) }
    @Test func dopoUnRitoccoSiAspettaQuellaBuona() { #expect(!sfocata.batte(buona, ritoccata: true)); #expect(buona.batte(buona, ritoccata: true)); #expect(piccola.batte(buona, ritoccata: true)) }
    @Test func seBastaNonSiRichiede() { #expect(buona.basta(per: 950_000)); #expect(!piccola.basta(per: 900_000)); #expect(!sfocata.basta(per: 100)) }
}
