<p align="center"><img src="sito/icona.png" width="112" alt="Icona di Largo"></p>
<h1 align="center">Largo</h1>
<p align="center">Libera spazio sull'iPhone. Gratis, senza abbonamento, a codice aperto.</p>
<p align="center"><a href="README.en.md">English</a></p>
<p align="center"><img src="docs/schermate/largo.webp" width="860" alt="Le foto da rivedere, una foto da eliminare o tenere, il riepilogo prima di eliminare e quello che occupa spazio"></p>

Scorri le foto: a sinistra le elimini, a destra le tieni. Prima che sparisca qualcosa rivedi tutto e puoi cambiare idea.

## Che cosa trova

| | |
|---|---|
| **Foto** | Doppioni, scatti quasi uguali, foto sfocate, screenshot che non servono più |
| **Video** | I più pesanti in cima: si eliminano, si accorciano o si comprimono |
| **Gmail** | Newsletter, codici scaduti e allegati pesanti, raccolti per mittente |
| **Google Drive** | File doppi, grandi o fermi da anni |
| **File** | Le cartelle che scegli tu, anche su iCloud Drive |
| **Contatti** | Le schede ripetute, unite dopo aver salvato una copia |

Nessuna app può svuotare "Eliminati di recente" o le memorie delle altre app: lo vieta iOS. Largo ti dice dove farlo.

## Installarla

Largo non è sull'App Store: si installa dal computer con [iloader](https://iloader.app). Servono un iPhone con iOS 27, il cavo e un Apple ID, anche gratuito.

1. Scarica `Largo.ipa` dall'[ultima versione](https://github.com/GabryOsas/Largo/releases/latest).
2. Collega l'iPhone, apri iloader, entra con il tuo Apple ID e scegli **Importa IPA**.
3. Sull'iPhone vai in Impostazioni, Generali, VPN e gestione dispositivi e autorizza il tuo Apple ID.

Con un Apple ID gratuito l'app dura sette giorni, poi si reinstalla sopra: le scelte restano. La guida completa, con anche [Gmail e Drive](https://gabryosas.github.io/Largo/gmail/), è [sul sito](https://gabryosas.github.io/Largo/).

## I tuoi dati

- Le foto si analizzano sul telefono. Largo non ha un server, non ha pubblicità e non chiede di registrarsi.
- Ogni eliminazione passa da un riepilogo, poi dalla conferma di iOS. Le foto restano 30 giorni in Eliminati di recente.
- Posta e file di Google vanno solo nel Cestino, mai eliminati per sempre. Il testo delle mail non viene letto.

## Com'è fatta

SwiftUI, senza librerie esterne. Il codice della versione 2 è nel ramo [`largo-2`](https://github.com/GabryOsas/Largo/tree/largo-2).

| Cartella | Che cosa c'è |
|---|---|
| [`app/`](app) | L'app, il widget e le prove che la usano nel simulatore |
| [`nucleo/`](nucleo) | Le decisioni, in Swift puro: gruppi di foto simili, piano per liberare spazio, posta, file, contatti |
| [`sito/`](sito) | Il sito, senza strumenti da installare |
| [`strumenti/`](strumenti) | Script per compilare, provare e guardare le schermate |
| [`docs/`](docs) | Identità grafica e servizi di Google |

[`PIANO.md`](PIANO.md) spiega ogni scelta: che cosa può fare davvero un'app, come lavora il motore, le regole di sicurezza.

**Compilarla.** Su un Mac con Xcode 27 e [XcodeGen](https://github.com/yonaskolb/XcodeGen): `cd app && xcodegen`, poi apri `Largo.xcodeproj`. Senza un Mac basta una copia di questa repo: il lavoro **Largo iOS** di GitHub Actions prepara il file per iPhone. Le prove del nucleo girano ovunque ci sia Swift, con `swift test` dentro `nucleo/`.

**Qualcosa non va?** [Segnalalo qui](https://github.com/GabryOsas/Largo/issues): scrivi modello di iPhone, versione di iOS e che cosa stavi facendo.

## Licenza

[MIT](LICENSE). Il carattere [Anybody](sito/Anybody-OFL.txt) è sotto SIL Open Font License. Gmail e Google Drive sono marchi di Google, che non ha niente a che fare con Largo.
