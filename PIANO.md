# Largo: fare spazio sull'iPhone

Nome provvisorio. "Fate largo" vuol dire fare spazio, e largo è anche il carattere usato nell'app (San Francisco nella versione larga).

Aggiornato il 23 dicembre 2026. iPhone 17 Pro, iOS 27, installazione con iloader come per Undercover.

---

## 1. Cosa può pulire davvero un'app

| Dato | Un'app può? | Cosa fa Largo |
|---|---|---|
| Foto e video | Sì, con il permesso completo. iOS chiede sempre una conferma sua | Tutta la parte principale dell'app |
| Album "Eliminati di recente" | **No**, nessuna app può svuotarlo **[Apple]**. Lo spazio si libera solo dopo averlo svuotato, o dopo 30 giorni | Lo dice chiaramente dopo ogni pulizia e porta in Foto |
| File e download | Solo la cartella che scegli tu **[Apple]** | Trova file grandi, doppi e vecchi |
| Contatti | Sì, con il permesso | Unisce i doppi, dopo aver salvato una copia di sicurezza |
| Cache delle altre app, "Dati di sistema" | **No**, ogni app è isolata **[Apple]** | Guida passo per passo, solo per le app che hai |

Trucchi scartati: riempire il disco per costringere iOS a svuotare le cache (consuma la memoria e non è previsto da Apple) e i collegamenti nascosti alle Impostazioni.

## 2. Swipewipe, funzione per funzione

Studiata su App Store, sito ufficiale, guida e recensioni (dicembre 2026).

| Swipewipe | A pagamento | In Largo |
|---|---|---|
| Destra tieni, sinistra elimina, annulla, contatore, info, condividi | limite di circa 20-30 foto, poi pubblicità | Uguale, senza limiti |
| Mesi con avanzamento e mese finito barrato | limite | Uguale; in più l'altezza della fascia dice quanto pesa il mese |
| In questo giorno, con serie di giorni | limite | Uguale |
| Recenti, A caso, Album, Segnalibri | limite | Uguale |
| Riepilogo prima di eliminare | | Uguale, e si apre in qualsiasi momento (loro solo alla fine) |
| Foto simili, sfocate, screenshot | sì | Motore nuovo (sezione 3): il loro è il difetto più citato nelle recensioni |
| Mappa dei luoghi | sì | Sì |
| Film del mese con musica | sì | Sì, tagliato a tempo |
| Riepilogo dell'anno | sì | Sì |
| Migliora foto, colora, togli sfondo | sì | Sì, tutto sul telefono |
| Comprimi, taglia e dividi video | sì | Sì, con stima del risparmio prima di iniziare |
| Widget e serie | | Sì |
| Statistiche, tema, avanzamento automatico | | Sì |

Difetti segnalati dagli utenti che Largo non deve avere: doppioni riconosciuti male, video senza avanti e indietro, elenco dei segnati visibile solo alla fine, blocco dopo poche foto.

## 3. Il motore

Tutto gira sul telefono, senza rete.

1. **Copie identiche.** Prima dimensione esatta in byte (`dataSize`, API pubblica da iOS 27) e misure, poi impronta SHA-256 dell'originale. Due file diversi non risultano mai uguali.
2. **Stesso momento.** Impronta visiva di Apple Vision (768 numeri, compressi a 256 byte). La soglia dipende dal tempo fra gli scatti: due foto a 2 secondi possono essere un po' diverse, due foto a un anno devono essere quasi uguali.
   - **Misurato il 23 dicembre** con Vision su macOS, 106 immagini (`Misura`): foto diverse hanno somiglianza 0,42 di mediana e 0,83 al 99,9%; gli scatti nitidi della stessa scena 0,97. Le impronte sono nelle prove (`Tests/NucleoTests/Dati`), quindi una soglia sbagliata le fa fallire.
   - **Nel simulatore Vision è inutilizzabile**: dà la stessa impronta a ogni foto. La prima versione ci mise 105 foto in un gruppo e propose di eliminarle. Ora l'app confronta foto a caso della libreria e, se si somigliano tutte, non propone niente. Solo nel simulatore l'impronta è sostituita dai colori, per provare le schermate.
   - **Raffiche vere**: solo 7 scene (35 fotogrammi di video liberi di Wikimedia, `Scene`): a 1 secondo di distanza tutte almeno 0,85, a 8 secondi mediana 0,82. È un campione piccolo: conferma la direzione, non garantisce la soglia.
   - **Non ancora misurato sull'iPhone vero.** Se lì le impronte fossero inutilizzabili come nel simulatore, `Simili.affidabili` spegne i gruppi invece di proporre foto sbagliate.
   - Oltre i dieci minuti deve combaciare anche la disposizione dei pixel, e quelle foto si mostrano senza proporle.
3. **Niente catene.** Una foto entra in un gruppo solo se somiglia a tutto il gruppo, non a una sola. È l'errore classico che unisce foto diverse.
4. **Pagine e schermate protette.** Appunti, documenti e screenshot si somigliano tutti: per loro la soglia è molto più severa, e alla fine si confrontano le immagini vere cella per cella (`Griglia`): un messaggio in più basta a separarle.
5. **Foto migliore.** Occhi aperti, qualità dei volti, nitidezza del soggetto, estetica, luce, risoluzione. L'app dice sempre il motivo della scelta. Preferite e foto modificate non vengono mai proposte per l'eliminazione.
6. **Le tue scelte.** Un piccolo modello impara dai tuoi swipe che cosa elimini. Si controlla da solo su scelte che non ha visto e parla solo se indovina almeno 9 volte su 10.
7. **Dimensioni vere.** Mai stime spacciate per misure: quando un peso è stimato c'è scritto "circa".

## 4. Grafica

Fonti: Human Interface Guidelines, Adopting Liquid Glass.

- **Le foto sono la grafica.** Niente sfumature viola, icone in quadratini colorati, etichette a pillola, scritte che spiegano l'ovvio.
- **Fasce.** Ogni mese è una fascia a tutta larghezza fatta con la sua foto migliore. Più alta = più pesante. Quando finisci il mese si assottiglia e il nome si barra.
- **Vetro solo sui comandi**, mai sui contenuti (regola Apple). Vetro trasparente sopra le foto, normale altrove.
- **Un solo carattere**, San Francisco: largo per i titoli, normale per il resto.
- **Colore con un significato solo:** rosso elimina, verde tieni. Tutto il resto è bianco e nero.
- **Ogni gesto ha anche un pulsante visibile.**
- Movimento breve e interrompibile: si può scorrere la foto successiva mentre la precedente sta ancora volando via.
- Chiaro, scuro, testo ingrandito, riduzione movimento e trasparenza, VoiceOver.

## 5. Struttura

| Parte | Dove | Come si prova |
|---|---|---|
| **Nucleo**: decisioni, gruppi, foto migliore, gusti, serie, contatti, file | `nucleo/`, Swift puro | Sul PC, `bash strumenti/provanucleo.sh` |
| **App**: Foto, Vision, video, schermate | `app/Largo` | Simulatore su GitHub |
| **Widget** | `app/Widget` | Simulatore e telefono |
| Modelli per migliorare e colorare | Real-ESRGAN general x4v3 (BSD-3), DDColor tiny (Apache-2.0) | Preparati su GitHub |

Le decisioni vanno su disco in un registro a cui si aggiunge soltanto: se l'app viene chiusa a metà non si perde nulla.

Compilazione su GitHub (`GabryOsas/Largo`, privato), sempre a comando. Minuti Mac gratuiti: circa 190 al mese in comune con gli altri progetti.

| Lavoro | Cosa fa | Minuti Mac |
|---|---|---|
| `Controllo` | Controlla i tipi di tutto il codice (`strumenti/controllo.sh`, si legge con `strumenti/esito.sh`) | 1 |
| `Largo iOS`, `prove` | Riempie un simulatore con foto e video veri (`strumenti/campioni.py`), usa l'app con le dita (`app/ProveUI`) e salva le schermate | 6-12 |
| `Largo iOS`, `ipa` | Prepara `Largo.ipa` per iloader | 3-4 |
| `Misura` | Impronte vere di Vision su macOS e nel simulatore, per scegliere le soglie. Con `sfondo` prova "Togli lo sfondo", che nel simulatore non parte | 1-9 |
| `Risorse` | Prepara modelli e musiche nella release `risorse` (gira su Linux) | 0 |

L'icona nasce da `strumenti/icona.py`: disegno scelto con Nano Banana, un paesaggio in tre fasce con quella in mezzo che se ne va.

## 6. Regole di sicurezza dell'app

1. Nessuna eliminazione senza un riepilogo che mostra cosa, quante e quanto pesano.
2. Uno swipe segna e basta. Si elimina solo dal riepilogo, e iOS chiede ancora conferma.
3. Un video compresso si controlla (durata, tracce, dimensione) prima di proporre l'eliminazione dell'originale.
4. Unendo copie, quella che resta eredita preferito e album.
5. Prima di unire contatti si salva una copia ripristinabile.
6. Niente rete: l'unica eccezione è scaricare da iCloud le tue foto e i nomi dei luoghi sulla mappa, entrambi servizi Apple.

## 7. Fonti

- Apple: [dataSize](https://developer.apple.com/documentation/photos/phassetresource/datasize-5lxva), [PHAssetChangeRequest](https://developer.apple.com/documentation/photos/phassetchangerequest), [accesso alle cartelle](https://developer.apple.com/documentation/uikit/providing-access-to-directories), [estetica delle foto](https://developer.apple.com/documentation/vision/calculateimageaestheticsscoresrequest), [impronta visiva](https://developer.apple.com/documentation/vision/generateimagefeatureprintrequest), [Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass), [materiali](https://developer.apple.com/design/human-interface-guidelines/materials), [Eliminati di recente non accessibile](https://developer.apple.com/forums/thread/719540)
- Swipewipe: [App Store](https://apps.apple.com/us/app/swipewipe-photo-cleaner/id1583884012), [guida](https://swipewipe.com/guides/best-photo-cleaner-apps-for-iphone)
- Installazione: [isideload](https://github.com/nab138/isideload) registra widget e gruppo condiviso con l'Apple ID gratuito
