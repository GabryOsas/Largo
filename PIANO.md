# Largo: fare spazio sull'iPhone

"Fate largo" vuol dire fare spazio, e largo è anche il carattere dell'app, che si allarga quando lo spazio si libera.

Aggiornato il 24 dicembre 2026. iPhone 17 Pro, iOS 27, installazione con iloader come per Undercover.

---

**Regola numero uno: c'è solo ciò che libera spazio.** Largo non è una seconda galleria. Il 23 dicembre, su richiesta, sono stati tolti film del mese, mappa, riepilogo dell'anno, ricerca, divisione dei video e, prima, i ritocchi alle foto. Una funzione nuova entra solo se alla fine c'è più spazio, sul telefono o nei 15 GB di Google.

Due schede: **Foto** (si scorre e si sceglie) e **Spazio** (cosa occupa di più e come toglierlo).

---

## 1. Cosa può pulire davvero un'app

| Dato | Un'app può? | Cosa fa Largo |
|---|---|---|
| Foto e video | Sì, con il permesso completo. iOS chiede sempre una conferma sua | Tutta la parte principale dell'app |
| Album "Eliminati di recente" | **No**, nessuna app può svuotarlo **[Apple]**. Lo spazio si libera solo dopo averlo svuotato, o dopo 30 giorni | Lo dice chiaramente dopo ogni pulizia e porta in Foto |
| File e download | Solo la cartella che scegli tu **[Apple]** | Trova file grandi, doppi e vecchi. Solo cestino, che in "Su iPhone" funziona (provato nel simulatore): dove non esiste, Largo non elimina e lo dice |
| iCloud Drive | Sì, nella cartella che scegli tu | Toglie dall'iPhone i file già su iCloud e fermi da tre mesi, senza eliminarli. **Da provare sul telefono**: il simulatore non ha iCloud |
| Gmail | Sì, con il tuo permesso e un progetto Google tuo | Raggruppa per mittente, trova codici scaduti e allegati pesanti, sposta nel Cestino, disiscrive |
| Google Drive | Sì, come sopra | File doppi, grandi, fermi da più di un anno. Sposta nel Cestino |
| Google Foto, posta iCloud | Foto: **no** **[Google]**. Posta: servirebbe una password che apre tutto | Non si fanno (`docs/servizi.md`) |
| Contatti | Sì, con il permesso | Unisce i doppi, dopo aver salvato una copia di sicurezza |
| Cache delle altre app, "Dati di sistema" | **No**, ogni app è isolata **[Apple]** | Guida passo per passo, solo per le app che hai |

Trucchi scartati: riempire il disco per costringere iOS a svuotare le cache (consuma la memoria e non è previsto da Apple) e i collegamenti nascosti alle Impostazioni.

## 2. Swipewipe, funzione per funzione

Studiata su App Store, sito ufficiale, guida e recensioni (dicembre 2026).

| Swipewipe | A pagamento | In Largo |
|---|---|---|
| Destra tieni, sinistra elimina, annulla, contatore, info, condividi | limite di circa 20-30 foto, poi pubblicità | Uguale, senza limiti |
| Mesi con avanzamento e mese finito | limite | Uguale; si ordinano anche per spazio occupato |
| In questo giorno, con serie di giorni | limite | Uguale |
| Recenti, A caso, Album, Segnalibri | limite | Uguale |
| Riepilogo prima di eliminare | | Uguale, e si apre in qualsiasi momento (loro solo alla fine) |
| Foto simili, sfocate, screenshot | sì | Motore nuovo (sezione 3): il loro è il difetto più citato nelle recensioni |
| Mappa, film del mese, riepilogo dell'anno, migliora foto, colora, togli sfondo | sì | **No**: non liberano spazio |
| Comprimi e taglia video | sì | Sì: il risparmio si vede prima di iniziare e il video nuovo prende il posto dell'originale |
| Widget e serie | | Sì |
| Statistiche, tema, avanzamento automatico | | Sì |

Quello che Swipewipe non ha:

| Funzione | Come lavora |
|---|---|
| **Libera spazio** (`Piano`) | Scegli quanto liberare. Le scelte sono messe in fila per spazio recuperato al secondo di attenzione, con la probabilità che tu elimini davvero. Se tieni tre video di fila, i video scendono e sale altro. Si ferma al traguardo |
| **Screenshot letti** (`Appunto`) | Vision legge il testo; regole scritte e provate riconoscono codici, biglietti, spedizioni, offerte, pagamenti, password. Si leggono solo gli screenshot, il testo non viene conservato. Scadono solo con una data scritta e già passata, o se sono codici usa e getta, pacchi e percorsi vecchi. Pagamenti e password non si propongono mai |
| **Analisi notturna** | Con il telefono in carica iOS lascia lavorare l'app (`BGProcessingTask`) |
| **Scelta a trascinamento** | Nelle griglie si passa il dito di lato e si scelgono più foto di fila, come in Foto |
| **Comandi** (`Comandi.swift`) | "Libera spazio" e "In questo giorno" da Siri, Spotlight, Comandi Rapidi e tasto Azione |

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
7. **Dimensioni vere.** Mai stime spacciate per misure: quando un peso è stimato c'è scritto "circa". "Fino a" è la somma vera di tutto ciò che si propone, mai una previsione di quanto si eliminerà.

## 4. Grafica

Seconda identità. L'idea è del 24 dicembre 2026, la forma di adesso del 25: **il riferimento è il video di Largo**, che all'utente piace. App, sito e video devono sembrare la stessa cosa.

**L'idea, in una riga: la parola si allarga quanto lo spazio liberato e spinge fuori le foto.** "Largo" è il nome che le fonderie italiane davano ai caratteri allargati, e "fate largo" vuol dire fare spazio: nome, carattere e funzione sono la stessa cosa.

**Che cosa aveva bocciato l'utente**, da non rifare: tutte le parole grandi uguali; VIA su ogni foto; comandi che non si capiva che fossero comandi; due foto uguali affiancate; tasti tondi, che con questo carattere non c'entrano niente; una grafica pulita ma senza carattere, che non somigliava più al video.

Le regole. Ogni misura sta in `Misure` e nessuna schermata ne inventa.

- **Una parola per pagina, e riempie la riga.** Le lettere sono alte uguali e si allargano finché la parola tocca i due margini. Sotto c'è una riga sola in carattere di sistema che dice quanto o che cosa.
- **I comandi sono lastre da bordo a bordo**, in fondo, squadrate e attaccate: rossa per eliminare, d'inchiostro per tenere o andare avanti. Dentro c'è la parola e, sotto, che cosa succede toccandola.
- **Nel mazzo il confine fra le due lastre si sposta con il dito.** Trascinando verso Elimina la lastra rossa si allarga e la parola con lei: è l'idea di Largo, e si vede prima di decidere.
- **Le foto scorrono in fila**: quella al centro segue il dito e dall'altra parte entra la prossima. Non si inclinano e non si colorano: che cosa succede lo dicono le lastre. La molla si può fermare a metà.
- **Un segno solo per scegliere**: il quadrato, nell'angolo di una foto o all'inizio di una riga. Rosso con la spunta vuol dire "si elimina"; nelle righe vuoto vuol dire "resta", sulle foto che restano non c'è niente.
- **Righe con un filo**, tutte della stessa altezza, con il peso a destra. Niente riquadri attorno.
- **Spigoli vivi**: lastre, segni ed etichette squadrati, foto e tasti piccoli 4, carta del mazzo 10. Niente pillole, cerchi, ombre, vetro, sfumature.
- **Le domande sono fogli di Largo**, non finestre di sistema: salgono dal fondo da bordo a bordo, sopra dicono che cosa succede, sotto la lastra dice quello che fa. «Annulla» sta in cima, dove le pagine hanno «Chiudi». Di iOS resta solo la sua conferma quando si eliminano le foto.
- **Le pagine piccole sono lo stesso foglio** (`foglio` in `Domanda.swift`): quanto liberi, informazioni di una foto, che cosa c'è in un mucchio. Alte quanto quello che contengono, si chiudono con «Chiudi», toccando fuori o tirandole giù. Anche i menu sono così (`opzioni`): un comando per riga, sotto che cosa fa; fra le scelte la spunta sta su quella di adesso.
- **Il video da comprimere o tagliare si sceglie in una pagina di Largo** (`SchermataVideo`), non nel selettore di iOS: ci sono tutti, dal più pesante, con peso e durata. Di sistema restano solo la conferma di iOS, il foglio Condividi e la scelta di una cartella, che un'app non può rifare.
- **Una cifra che cambia mentre la guardi non sposta niente**: `Titolo(cambia: true)` tiene sempre la stessa altezza.
- **Foto e video stanno grandi quanto sono fatti**, con gli angoli da 10 e la carta intorno: nessun riquadro che li contiene.
- **La riga sotto un nome o un titolo** è sempre `didascalia`: un corpo solo, un tono solo.
- **Si torna sempre indietro.** Nel mazzo "Indietro" risale anche sulle foto decise un altro giorno. Nel riepilogo le foto a cui togli la spunta restano in vista, e una lastra le tiene o le rimette tutte.
- **Una foto per gruppo nei doppioni**: le copie sono identiche, conta quante sono e quanto liberano.
- **Quattro colori con un compito.** Carta da zucchero (`#A9C6DE`) è lo spazio libero, inchiostro (`#101214`) è quello che c'è scritto, rosso (`#C41B13`) solo per eliminare, azzurro scuro (`#8DB0CC`) per quello che si tocca dentro la pagina. Al buio carta e inchiostro si scambiano.
- **Una parola non si schiaccia mai**: se non ci sta si stringe poco, poi rimpicciolisce tutta, e un nome lungo va su due righe.
- **Mentre carica, solo il titolo.** Finché non si sa che foto ci sono non compare nessuna riga e non si dice "niente" o "viste tutte"; poi la pagina compare tutta insieme, ferma: si muove solo la fascia in fondo. Un peso ancora stimato non si scrive, oppure ha "circa" davanti.
- **Una foto nitida non torna mai sfocata** (`Nitidezza` nel nucleo), e la Live Photo si carica solo quando la tocchi.
- **Gmail e Drive con il loro marchio**, chi scrive con il suo nome e basta: niente iniziali in un tondo. Nessuna illustrazione: all'ingresso ci sono la parola e le foto.
- **Movimento**: molle brevi che si interrompono con il dito. Con Riduci movimento tutto cambia senza animazione.

**Perché questa e non le altre.** Tre criteri: si riconosce anche senza logo; cambia mentre si libera spazio, non è una decorazione; regge a dimensioni diverse senza inventare forme nuove. Confronto in `docs/identita/alternative.jpg` (sono bozze: nel Volantino gli oggetti ritagliati sono tagliati male, la scelta non dipende da quello).

| Idea | Che cos'era | Perché no |
|---|---|---|
| **Largo** (scelta) | Lettere che si allargano nello spazio liberato | Passa tutti e tre i criteri |
| Volantino | "Sgombero cantine": giallo e nero, scritte da manifesto, oggetti ritagliati | È un manifesto fermo: togliere foto non cambia niente. Giallo e nero grassi si vedono ovunque |
| Cartello | "Passo carrabile": segnaletica, strisce, lamiera | Dice "vietato", non "fai spazio"; riporta ai riquadri con gli angoli tondi |

**Immagini generate** (`docs/identita/immagini.jpg`). Provate foto realistiche e stampe a retino fatte con Nano Banana. Le prime sembravano foto da eliminare, le seconde confondevano accanto alle voci: nell'app non ne resta nessuna.

**Dove sta.** Carattere e colori in `app/Comune/Lettere.swift`, misure, righe, lastre, testate e movimenti in `app/Largo/Base/Stile.swift`. Le schermate non contengono colori né caratteri. L'icona nasce da `strumenti/icona.py`: LAR e GO larghi uguali, due lettere si prendono il posto di tre (varianti in `docs/identita/icone.jpg`).

**Da rivedere insieme**: `docs/identita/app.webp`, l'app vera nel simulatore. Le tavole di partenza (`schermate.jpg`, `schermate-scuro.jpg`, `animazione.mp4`, `prova.html`) mostrano l'idea prima del video e valgono solo come storia.

La prima versione (App Store, tessere, vetro, carattere di sistema) è nella storia di `main`.

## 4 bis. Gmail e Drive

Fattibilità e fonti in `docs/servizi.md`, passi per collegarli in `sito/gmail/`. Provati solo con servizi finti: **nessuna prova ha mai toccato posta o file veri**.

- **Dividere la posta senza leggerla tutta** (`Spoglio`). Un elenco di 500 messaggi costa 5 unità, un messaggio 20. Si legge un messaggio a caso, si scopre chi lo manda, si chiede l'elenco dei suoi e si tolgono dal mucchio. A caso, chi ha scritto di più esce per primo. Su 20.000 messaggi finti ne legge meno di 400.
- **Le protezioni stanno dentro la ricerca** (`Filtro.testo`): non esiste un modo di cercare senza. Si ricontrollano sul messaggio letto e di nuovo un attimo prima di spostare. Fuori: importanti, con stella, inviati, con etichette tue, acquisti, prenotazioni, ultimi 30 giorni, e chiunque a cui tu abbia mai scritto. Gli avvisi automatici solo dopo un anno, i codici dopo due giorni. Gli allegati pesanti possono stare nella posta principale: si propongono uno per uno, con mittente e oggetto, e mai tutti insieme.
- **Il peso di un mittente è una stima** e c'è scritto "circa". Dei più grossi si leggono altri messaggi: se ne spunta uno di un altro mittente, restano solo quelli letti davvero.
- **Disiscriversi** con un tocco solo se la firma verificata da Gmail copre le due righe che lo permettono (RFC 8058). Altrimenti si apre la pagina del mittente.
- **Le risposte vuote sono normali.** Con `fields`, una ricerca che non trova niente torna 204 senza corpo, non `{}`: con la prima casella vera (22.000 mail) Largo si fermava lì. La casella finta delle prove deve rispondere come Gmail, testo per testo (`GmailFinta`), non solo con dati già pronti. Un attimo senza rete si riprova tre volte.
- **Drive**: due file sono uguali solo con la stessa impronta e lo stesso peso. Restano fuori quelli con la stella, di altri, e le copie condivise.
- **Accesso**: pagina di Google aperta da iOS, PKCE, nessun segreto nell'app, chiavi nel Portachiavi di questo iPhone. Il codice del progetto si incolla nell'app, non sta nel repository.
- **L'accesso non cade da solo.** Con l'iPhone bloccato il Portachiavi non risponde e prima sembrava che l'accesso fosse scaduto. Adesso si distingue "non c'è" da "non si può leggere", le chiavi si leggono dopo il primo sblocco e restano in memoria durante una lettura. Solo un `invalid_grant` di Google scollega; un secondo 401 è un errore di Google e si riprova. Resta un caso che l'app non può evitare: un progetto Google di tipo *External* ancora *in prova* perde l'accesso ogni 7 giorni. La guida fa creare un progetto personale, che non ha quel limite, e dice come uscirne a chi ne ha già uno.
- **Quello che è stato letto resta mezza giornata** sull'iPhone (`posta.json`, protetto), così riaprendo l'app non si ricomincia. Prima di spostare si ricontrolla comunque ogni messaggio.
- **Una schermata sola per tutti e due** (`app/Largo/Servizi`): lista, scorrimento con lo stesso nastro delle foto, riepilogo, cestino con "Rimetti tutto a posto". Le scelte stanno in `Scrutinio`, nel nucleo.

## 5. Struttura

| Parte | Dove | Come si prova |
|---|---|---|
| **Nucleo**: decisioni, gruppi, foto migliore, gusti, serie, contatti, file, posta, Drive | `nucleo/`, Swift puro | Sul PC, `bash strumenti/provanucleo.sh` |
| **App**: Foto, Vision, video, schermate | `app/Largo` | Simulatore su GitHub |
| **Widget** | `app/Widget` | Simulatore e telefono |

Le decisioni vanno su disco in un registro a cui si aggiunge soltanto: se l'app viene chiusa a metà non si perde nulla. Anche il mazzo aperto (`Ripresa`, `mazzo.json`): iOS chiude le app in sottofondo quando gli serve memoria, e riaprendo Largo si torna sulla stessa foto. Le foto e i video che stanno su iCloud si richiedono finché non arrivano (`Foto`, `Filmato`), e se tardano c'è scritto perché.

Foto risponde a una richiesta per volta e può far aspettare. Ogni chiamata che blocca (`PHAssetResource.assetResources`, miniature sincrone) passa da `Archivista.aParte`, mai dal filo dell'interfaccia: aprendo Informazioni durante la prima analisi l'app si congelava. Vale anche per il lettore video: `AVPlayer.currentTime()` aspetta che il video sia aperto, e con un file pesante fermava l'interfaccia per decine di secondi. A che punto è lo dice `AVPlayer.segui` (`CartaVista.swift`), che avvisa e non blocca. L'analisi si ferma a ogni foto, non a ogni blocco, quando si comprime, si taglia o si elimina (`Scansione.cedi`): con un blocco intero ancora in corso la compressione non finiva in tempo. Un `AVAssetReader` si chiude solo quando nessuno sta leggendo: annullando durante una lettura l'app cadeva, quindi l'annullamento alza una bandierina e il lettore si chiude alla fine (`Compressore.comprimi`).

Compilazione su GitHub (`GabryOsas/Largo`, **pubblico** dal 23 dicembre: i Mac sono gratuiti e senza limite di minuti), sempre a comando.

| Lavoro | Cosa fa | Minuti Mac |
|---|---|---|
| `Controllo` | Controlla i tipi di tutto il codice (`strumenti/controllo.sh`, si legge con `strumenti/esito.sh`) | 1 |
| `Largo iOS`, `prove` | Riempie un simulatore con foto e video veri (`strumenti/campioni.py`), usa l'app con le dita (`app/ProveUI`) e salva le schermate. Un Mac compila, poi con `tutte` provano quattro Mac insieme. Se GitHub non ha Mac liberi il gruppo risulta annullato: `bash strumenti/insisti.sh <id>` lo rilancia finché non parte. `testVideo` va prima di `testVideoTaglia`: la seconda accorcia l'unico video pesante | 10-25 |
| `Largo iOS`, `ipa` | Prepara `Largo.ipa` per iloader | 3-4 |
| `Misura` | Impronte vere di Vision su macOS e nel simulatore, per scegliere le soglie. | 3-9 |

**Seconda strada, Codemagic** (`codemagic.yaml`), per quando GitHub non ha Mac liberi (anche solo per il controllo dei tipi, un minuto): 250 minuti gratuiti al mese su Mac mini M2, un lavoro per volta, fatturazione spenta. Si avvia dal sito, app Largo: `ipa` prepara il file, `prove` usa l'app nel simulatore dell'iPhone 17 Pro con le prove elencate in `QUALI`. Legge il repository dal suo indirizzo pubblico, senza permessi su GitHub. Lì `testVideo` e `testObiettivo` passano, `testVideoTaglia` si prova solo su GitHub. Scartati Bitrise (vuole una carta) e, per ora, CircleCI (circa 150 minuti).

Le schermate si guardano con `strumenti/foglio.py` (tutte, dopo una prova) e `strumenti/anteprima.py` (fogli ordinati da far vedere, in `schermate/`).

**Pubblicare**: il file per tutti è `Largo.ipa` nell'ultima versione su GitHub (`gh release create vX.Y Largo.ipa --latest`). Il nome non cambia, perché il sito punta a `releases/latest/download/Largo.ipa`; `risorse` resta una versione preliminare. Il sito sta in `sito/`, italiano e inglese, e va online con `bash strumenti/sito.sh`.

## 6. Regole di sicurezza dell'app

1. Nessuna eliminazione senza un riepilogo che mostra cosa, quante e quanto pesano.
2. Uno swipe segna e basta. Si elimina solo dal riepilogo, e iOS chiede ancora conferma.
3. Un video compresso si controlla (durata, tracce, dimensione) prima di proporre l'eliminazione dell'originale.
4. Unendo copie, quella che resta eredita preferito e album.
5. Prima di unire contatti si salva una copia ripristinabile.
6. Di un gruppo di doppioni resta sempre almeno una foto, a meno che si scelga a parole il contrario: il cestino su un gruppo chiede, il riepilogo avvisa e propone di tenerne una, la griglia non lascia eliminare tutte le copie senza dirlo (`Gruppo.senzaSuperstiti`).
7. Una scelta si vede subito, e la foto resta dov'è: nel riepilogo si toglie o si rimette la spunta, il totale cambia all'istante. Le schermate leggono `Libreria.scelta`, mai `decisioni` (che non avvisa SwiftUI: il cestino restava fermo finché non lo si riapriva).
8. Rete solo per scaricare da iCloud una foto o un video da mostrare o comprimere e, se li colleghi, per parlare con Google. Nessun server di mezzo.
9. Posta e file: sempre nel cestino, mai eliminazione definitiva. Il codice non contiene nessuna chiamata che elimini per sempre o che invii posta. Dove il cestino non c'è, non si elimina.
10. Le righe non si spostano sotto il dito: l'avanzamento dell'analisi occupa il posto della frase, non una riga in più. Sotto "Fai largo" le righe nuove entrano solo quando si trova qualcosa.
11. Quello che serve solo a far bella la schermata finale non fa aspettare chi elimina: mezzo secondo, poi si va avanti.

## 7. Fonti

- Apple: [dataSize](https://developer.apple.com/documentation/photos/phassetresource/datasize-5lxva), [PHAssetChangeRequest](https://developer.apple.com/documentation/photos/phassetchangerequest), [accesso alle cartelle](https://developer.apple.com/documentation/uikit/providing-access-to-directories), [estetica delle foto](https://developer.apple.com/documentation/vision/calculateimageaestheticsscoresrequest), [impronta visiva](https://developer.apple.com/documentation/vision/generateimagefeatureprintrequest), [Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass), [materiali](https://developer.apple.com/design/human-interface-guidelines/materials), [Eliminati di recente non accessibile](https://developer.apple.com/forums/thread/719540)
- Swipewipe: [App Store](https://apps.apple.com/us/app/swipewipe-photo-cleaner/id1583884012), [guida](https://swipewipe.com/guides/best-photo-cleaner-apps-for-iphone)
- Installazione: [isideload](https://github.com/nab138/isideload) registra widget e gruppo condiviso con l'Apple ID gratuito
