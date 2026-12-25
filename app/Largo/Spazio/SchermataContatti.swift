import Contacts
import SwiftUI
import Nucleo

struct SchermataContatti: View {
    @State private var rubrica = Rubrica()
    /// I doppioni in attesa di conferma.
    @State private var daUnire: [Doppione] = []
    @Environment(\.dismiss) private var esci

    var body: some View {
        List {
            switch rubrica.stato {
            case .daChiedere: vuoto("Contatti", "Largo trova le schede doppie da numeri, email e nomi. Prima di unirle salva una copia della rubrica.")
            case .negato: vuoto("Contatti", "Largo non li vede. In Impostazioni tocca Contatti e consenti l'accesso completo.")
            case .legge: vuoto("Contatti", "Leggo la rubrica.")
            case .pronto where rubrica.doppioni.isEmpty: vuoto("Nessun doppio", "\(Formati.quanti(rubrica.quanti, "contatto controllato", "contatti controllati")).")
            case .pronto:
                let certi = rubrica.doppioni.filter { $0.certezza == .certo }, forse = rubrica.doppioni.filter { $0.certezza == .soloNome }
                Titolo("Contatti", "\(Formati.quanti(rubrica.doppioni.count, "persona ha", "persone hanno")) più schede. Prima di unirle Largo salva una copia della rubrica.").voceTitolo()
                if !certi.isEmpty { TitoloSezione("Stesso numero o email").voceTitolo(); ForEach(certi) { riga($0).voceElenco() } }
                if !forse.isEmpty { TitoloSezione("Solo lo stesso nome", "Potrebbero essere persone diverse: guardale una per una.").voceTitolo(); ForEach(forse) { riga($0).voceElenco() } }
            }
            if let c = rubrica.copia { VStack(alignment: .leading, spacing: 4) { ShareLink(item: c) { Tasto.Scritta(testo: "Condividi la copia della rubrica", simbolo: "square.and.arrow.up") }; Text("Salvata prima dell'unione. Si apre con Contatti e ripristina ogni scheda.").didascalia() }.voceElenco(false) }
        }
        .elenco()
        .fondo {
            let certi = rubrica.doppioni.filter { $0.certezza == .certo }
            if rubrica.stato == .daChiedere { Lastre(Lastra("Continua", sotto: "iOS chiede il permesso") { Task { await rubrica.apri() } }) }
            else if rubrica.stato == .negato { Lastre(Lastra("Impostazioni", sotto: "tocca Contatti, poi Accesso completo", detto: "Apri Impostazioni") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }) }
            else if certi.count > 1 { Lastre(Lastra("Unisci \(certi.count)", sotto: "quelli con lo stesso numero o email", lavora: rubrica.lavora) { daUnire = certi }).modifier(chiede(certi)) }
        }
        .pagina("Contatti doppi", dopo: true, indietro: "Spazio", torna: { esci() })
        .alert(rubrica.esito?.titolo ?? "", isPresented: Binding(get: { rubrica.esito != nil }, set: { if !$0 { rubrica.esito = nil } })) { Button("OK") {} } message: { Text(rubrica.esito?.testo ?? "") }
        .task { await rubrica.controlla() }
    }

    private func vuoto(_ t: String, _ d: String) -> some View { Titolo(t, d).voceTitolo() }

    private func chiede(_ d: [Doppione]) -> Conferma {
        Conferma(doppioni: d, aperta: Binding(get: { !daUnire.isEmpty && daUnire.map(\.id) == d.map(\.id) }, set: { if !$0 { daUnire = [] } })) { Task { await rubrica.unisci(d) } }
    }

    /// La domanda si apre dal pulsante toccato.
    private struct Conferma: ViewModifier {
        var doppioni: [Doppione]
        @Binding var aperta: Bool
        var unisci: () -> Void
        func body(content: Content) -> some View {
            content.confirmationDialog(doppioni.count == 1 ? "Unire \(doppioni[0].persone.count) schede di \(doppioni[0].persone[0].completo)?" : "Unire \(doppioni.count) persone?", isPresented: $aperta, titleVisibility: .visible) {
                Button("Unisci", action: unisci)
            } message: { Text("Resta la scheda più completa, con i recapiti delle altre. Prima Largo salva una copia della rubrica. Le note delle schede eliminate si perdono.") }
        }
    }

    private func riga(_ d: Doppione) -> some View {
        let m = Contatti.mancanti(d)
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(d.persone.enumerated()), id: \.element.id) { i, p in
                VStack(alignment: .leading, spacing: 1) {
                    HStack { Text(p.completo).font(.body.weight(i == 0 ? .bold : .regular)); Spacer(); Text(i == 0 ? "Resta" : "Si unisce").font(.subheadline.weight(i == 0 ? .bold : .regular)) }
                    Text((p.telefoni + p.email).joined(separator: ", ")).font(.subheadline).lineLimit(2)
                }
            }
            HStack {
                let n = m.telefoni.count + m.email.count
                Text(n == 0 ? "Nessun recapito nuovo" : "Aggiunge \((m.telefoni + m.email).joined(separator: ", "))").font(.subheadline.weight(.semibold)).lineLimit(2)
                Spacer()
                Tasto("Unisci") { daUnire = [d] }.disabled(rubrica.lavora).modifier(chiede([d]))
            }
        }
    }
}

@MainActor @Observable final class Rubrica {
    enum Stato { case daChiedere, negato, legge, pronto }
    private(set) var stato = Stato.daChiedere
    private(set) var doppioni: [Doppione] = []
    private(set) var quanti = 0
    private(set) var lavora = false
    private(set) var copia: URL?
    var esito: (titolo: String, testo: String)?

    func controlla() async {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized, .limited: await leggi()
        case .denied, .restricted: stato = .negato
        default: stato = .daChiedere
        }
    }

    func apri() async {
        let si = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
        if si { await leggi() } else { stato = .negato }
    }

    private func leggi() async {
        if stato != .pronto { stato = .legge }
        let (d, n) = await Task.detached(priority: .userInitiated) { () -> ([Doppione], Int) in
            let k = [CNContactIdentifierKey, CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey, CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactImageDataAvailableKey, CNContactPostalAddressesKey, CNContactBirthdayKey, CNContactUrlAddressesKey] as [CNKeyDescriptor]
            let r = CNContactFetchRequest(keysToFetch: k)
            r.unifyResults = true
            var p: [Persona] = []
            try? CNContactStore().enumerateContacts(with: r) { c, _ in
                p.append(Persona(id: c.identifier, nome: c.givenName, cognome: c.familyName, azienda: c.organizationName, telefoni: c.phoneNumbers.map(\.value.stringValue), email: c.emailAddresses.map { $0.value as String },
                                 foto: c.imageDataAvailable, altri: c.postalAddresses.count + c.urlAddresses.count + (c.birthday == nil ? 0 : 1)))
            }
            return (Contatti.doppioni(p), p.count)
        }.value
        doppioni = d; quanti = n; stato = .pronto
    }

    func unisci(_ d: [Doppione]) async {
        guard !lavora else { return }
        lavora = true
        defer { lavora = false }
        let r = await Task.detached(priority: .userInitiated) { () -> Result<(Int, URL), Error> in
            Result {
                let casa = CNContactStore()
                let copia = try Self.salvaCopia(casa)
                var n = 0
                for x in d { try Self.unisci(x, casa); n += 1 }
                return (n, copia)
            }
        }.value
        switch r {
        case let .success((n, u)): copia = u; esito = (n == 1 ? "Contatto unito" : "Uniti \(n) contatti", "La copia della rubrica com'era prima sta in fondo a questa pagina."); Vibra.riuscito()
        case let .failure(e): esito = ("Unione non riuscita", e.localizedDescription)
        }
        await leggi()
    }

    /// Tutta la rubrica in formato vCard, foto comprese.
    nonisolated private static func salvaCopia(_ casa: CNContactStore) throws -> URL {
        var tutti: [CNContact] = []
        try casa.enumerateContacts(with: CNContactFetchRequest(keysToFetch: [CNContactVCardSerialization.descriptorForRequiredKeys()])) { c, _ in tutti.append(c) }
        let cartella = URL.documentsDirectory.appendingPathComponent("Copie rubrica")
        try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let u = cartella.appendingPathComponent("Contatti \(f.string(from: Date())).vcf")
        try CNContactVCardSerialization.data(with: tutti).write(to: u, options: .atomic)
        // Bastano le ultime cinque.
        let vecchie = ((try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent > $1.lastPathComponent }.dropFirst(5)
        vecchie.forEach { try? FileManager.default.removeItem(at: $0) }
        return u
    }

    nonisolated private static func unisci(_ d: Doppione, _ casa: CNContactStore) throws {
        let k = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey, CNContactJobTitleKey, CNContactDepartmentNameKey, CNContactMiddleNameKey, CNContactNicknameKey, CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactPostalAddressesKey, CNContactUrlAddressesKey, CNContactSocialProfilesKey, CNContactInstantMessageAddressesKey, CNContactRelationsKey, CNContactDatesKey, CNContactBirthdayKey, CNContactImageDataKey] as [CNKeyDescriptor]
        let schede = try d.persone.map { try casa.unifiedContact(withIdentifier: $0.id, keysToFetch: k) }
        guard let resta = schede[0].mutableCopy() as? CNMutableContact else { return }
        let m = Contatti.mancanti(d)
        for a in schede.dropFirst() {
            if resta.givenName.isEmpty { resta.givenName = a.givenName }
            if resta.familyName.isEmpty { resta.familyName = a.familyName }
            if resta.organizationName.isEmpty { resta.organizationName = a.organizationName }
            if resta.jobTitle.isEmpty { resta.jobTitle = a.jobTitle }
            if resta.departmentName.isEmpty { resta.departmentName = a.departmentName }
            if resta.middleName.isEmpty { resta.middleName = a.middleName }
            if resta.nickname.isEmpty { resta.nickname = a.nickname }
            if resta.birthday == nil { resta.birthday = a.birthday }
            if resta.imageData == nil { resta.imageData = a.imageData }
            resta.phoneNumbers += a.phoneNumbers.filter { x in m.telefoni.contains(x.value.stringValue) && !resta.phoneNumbers.contains { $0.value.stringValue == x.value.stringValue } }
            resta.emailAddresses += a.emailAddresses.filter { x in m.email.contains(x.value as String) && !resta.emailAddresses.contains { $0.value == x.value } }
            resta.postalAddresses += a.postalAddresses.filter { x in !resta.postalAddresses.contains { $0.value == x.value } }
            resta.urlAddresses += a.urlAddresses.filter { x in !resta.urlAddresses.contains { $0.value == x.value } }
            resta.socialProfiles += a.socialProfiles.filter { x in !resta.socialProfiles.contains { $0.value == x.value } }
            resta.instantMessageAddresses += a.instantMessageAddresses.filter { x in !resta.instantMessageAddresses.contains { $0.value == x.value } }
            resta.contactRelations += a.contactRelations.filter { x in !resta.contactRelations.contains { $0.value == x.value } }
            resta.dates += a.dates.filter { x in !resta.dates.contains { $0.value == x.value } }
        }
        let r = CNSaveRequest()
        r.update(resta)
        for a in schede.dropFirst() { if let x = a.mutableCopy() as? CNMutableContact { r.delete(x) } }
        try casa.execute(r)
    }
}
