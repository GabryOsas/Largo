# Quello che resta da fare a te

Largo 2 è pronto sul ramo `largo-2`. Questi passi li puoi fare solo tu, perché servono il tuo account, le tue password o un tuo sì. In quest'ordine.

## 1. Guarda la grafica nuova (5 minuti)

Apri `docs/identita/app.jpg`: sono schermate vere dell'app nel simulatore. Per sentire il movimento apri `docs/identita/prova.html` nel browser e usala con il mouse. Le idee scartate sono in `docs/identita/alternative.jpg`, il perché in `PIANO.md`, sezione 4. Se non ti convince dillo: colori, carattere e forme stanno in due file soli.

## 2. Installa Largo.ipa con iloader

Il file è `Largo.ipa` nella cartella di questo ramo, oppure in fondo a [questa pagina di GitHub](https://github.com/GabryOsas/Largo/actions/runs/51533952518) per 14 giorni. Si installa come la prima versione e prende il posto di quella che hai: le scelte già fatte restano. Prova le foto, i video e i file. Gmail e Drive per ora dicono "Da collegare".

**Da guardare sul telefono**, perché il simulatore non ha iCloud. In File e download apri una cartella di iCloud Drive:

- scegli un file e tocca "Lascia su iCloud". Se iOS non lo permette per le cartelle scelte da te, Largo lo dice e il file resta dov'è;
- elimina un file che non ti serve e controlla che sia in Eliminati di recente dell'app File.

## 3. Collega Gmail e Drive (10 minuti, dal computer, gratis)

Usa **lo stesso account Google** della posta da pulire: un progetto personale funziona solo con l'account che l'ha creato. Non attivare la fatturazione, non serve.

1. Apri [la pagina per i progetti personali di Google](https://console.cloud.google.com/auth/overview/personal), scegli un progetto nuovo e **iOS** come tipo di applicazione.
2. Come Bundle ID scrivi `com.gabryosas.largo`. Lascia vuoti App Store ID e Team ID, e lascia spento App Check. Accetta le condizioni se ti stanno bene e tocca Continua.
3. Copia il **Client ID**: finisce con `.apps.googleusercontent.com`. Mandalo sul telefono come preferisci: non è una password.
4. Con lo stesso progetto selezionato in alto, attiva [Gmail API](https://console.cloud.google.com/apis/library/gmail.googleapis.com) e [Google Drive API](https://console.cloud.google.com/apis/library/drive.googleapis.com).
5. Sul telefono: Spazio, Gmail, incolla il codice, **Collega Gmail**. Si apre la pagina di Google: entra e lascia la spunta sul permesso. Poi lo stesso con Drive, senza rimettere il codice.

La prima volta scegli un mittente solo, spostalo nel Cestino, controlla in Gmail che sia giusto e usa "Rimetti tutto a posto". Con la posta vera non è mai stato provato: finora ho usato solo una casella finta.

**Per tornare indietro:** "Scollega" dentro Largo, oppure [i collegamenti del tuo account Google](https://myaccount.google.com/connections).

## 4. Dimmi se unire

Il ramo `largo-2` non è unito a `main`. Quando ti va bene, basta un sì.
