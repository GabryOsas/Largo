# Pulire Gmail, Drive e iCloud: che cosa si può fare

Verificato il 24 dicembre 2026 sulla documentazione ufficiale di Google, Apple e IETF. Dove la documentazione non basta c'è scritto **da provare sul telefono**.

## In una riga

| Servizio | Esito | A quale costo |
|---|---|---|
| **Gmail** | **Si può.** Leggere mittenti, date e pesi, spostare nel cestino, disiscriversi | Un progetto Google Cloud personale e gratuito, creato una volta sola con il tuo account. Funziona solo per quell'account |
| **Google Drive** | **Si può.** File grandi, doppioni esatti, file mai aperti, cestino | Lo stesso progetto. Il permesso è ampio: Google non ne offre uno più stretto che permetta di cestinare file già esistenti |
| **iCloud Drive** | **Si può**, nella cartella che scegli tu. Eliminare finisce in Eliminati di recente | Nessuno |
| **Lasciare un file solo su iCloud** | **Previsto da Apple**, ma i documenti non dicono se vale per cartelle scelte dall'utente. **Da provare sul telefono** | Nessuno. Se iOS rifiuta, l'app lo dice e non elimina niente |
| **Google Foto** | **Non si può.** Dal 31 marzo 2025 un'app vede e modifica solo le foto che ha caricato lei | Non si fa |
| **Posta iCloud** | **Si potrebbe**, con IMAP | Una password per app che apre tutta la posta, senza limiti. Non si fa in questa versione |

## Gmail

### Permesso

- Serve `gmail.modify`: legge, etichetta e sposta nel cestino. Non può eliminare saltando il cestino, quindi neanche un errore dell'app può farlo. [Ambiti Gmail](https://developers.google.com/workspace/gmail/api/auth/scopes), [messages.trash](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.messages/trash)
- `gmail.metadata` sembra più stretto, ma non permette di cercare (`q`) né di cestinare. Non basta. [messages.list](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.messages/list)
- `gmail.modify` permetterebbe anche di leggere i testi e inviare posta. Largo chiede sempre `format=metadata`, cioè solo intestazioni e peso, e non contiene codice che invia.

### Verifica di Google: non serve

`gmail.modify` e `drive` sono ambiti **riservati** (*restricted*). Un'app pubblica che li usa deve passare una verifica. Ci sono tre strade:

| Tipo di progetto | Verifica | Avviso "app non verificata" | Scadenza | Chi può usarlo |
|---|---|---|---|---|
| **Personal** | No | No | Nessuna a 7 giorni | Solo l'account che ha creato il progetto |
| External, *Testing* | No | Sì | **L'accesso scade dopo 7 giorni** | Fino a 100 persone elencate a mano |
| External, *In production*, non verificata | No, sotto i 100 utenti | Sì | Nessuna a 7 giorni | Fino a 100 persone in tutto |

**Scelta: Personal.** È una modalità di Google fatta per chi usa la propria app da solo. La scelta è definitiva: un progetto Personal non può diventare pubblico. Per dare Gmail e Drive ad altri servirebbe un progetto nuovo e la verifica. Fonti: [Manage App Audience](https://support.google.com/cloud/answer/15549945), [Quick setup for personal use](https://support.google.com/cloud/answer/15544987#personal-mode-onboarding), [quando la verifica non serve](https://support.google.com/cloud/answer/13464323)

La verifica di sicurezza annuale riguarda le app che passano i dati da un server. Largo non ne ha. [Verifica degli ambiti riservati](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification)

### Costo in denaro: zero

Dal 1° aprile 2027 Google farà pagare le API di Workspace oltre certe soglie, ma solo ai progetti iscritti allo *Scaled Tier*. Lo *Standard Tier*, quello di partenza, non produce mai addebiti: oltre i limiti le richieste rallentano. Non serve attivare la fatturazione. [Quote Gmail](https://developers.google.com/workspace/gmail/api/reference/quota), [quote Drive](https://developers.google.com/workspace/drive/api/guides/limits)

### Velocità: il vero limite

Google concede 6.000 unità al minuto per utente. Leggere un messaggio ne costa 20, quindi 300 messaggi al minuto: una casella da 20.000 messaggi richiederebbe più di un'ora.

Un elenco invece costa 5 unità e restituisce fino a 500 messaggi. Largo quindi **non legge un messaggio alla volta**:

1. chiede gli elenchi (promozioni, social, aggiornamenti, allegati pesanti);
2. legge un solo messaggio e scopre il mittente;
3. chiede l'elenco di tutto ciò che viene da quel mittente e lo toglie dal mucchio;
4. ricomincia dal primo messaggio rimasto.

Con 300 mittenti bastano circa 7.500 unità, un minuto e mezzo invece di un'ora. Il peso di un gruppo si calcola su un campione e si scrive "circa"; per gli allegati pesanti si legge il peso vero.

### Protezioni

Non si propongono mai messaggi importanti, con stella, inviati, con etichette tue, da persone con cui hai scambiato posta, o degli ultimi 30 giorni. I codici si propongono quando hanno più di un giorno.

### Lo spazio

La posta nel cestino **conta ancora** nei 15 GB e si cancella da sola dopo 30 giorni. Largo lo dice e apre il cestino di Gmail: svuotarlo spetta a te. [Spazio Google](https://support.google.com/mail/answer/6374270), [cestino di Gmail](https://support.google.com/mail/answer/7401)

### Disiscriversi dalle newsletter

Lo standard è [RFC 8058](https://www.rfc-editor.org/rfc/rfc8058.txt).

- Si può fare con un tocco se il messaggio ha `List-Unsubscribe` con un indirizzo https e `List-Unsubscribe-Post: List-Unsubscribe=One-Click`, e se una firma DKIM valida copre tutte e due le righe.
- L'app manda una richiesta POST, senza cookie né credenziali e senza seguire reindirizzamenti, **solo dopo il tuo sì**: lo standard vieta di farlo da soli.
- Se c'è solo un indirizzo web normale, Largo apre la pagina. Se c'è solo un indirizzo email, non propone la disiscrizione, perché dovrebbe inviare posta.
- Una risposta positiva del mittente vuol dire "ricevuto", non "non scriverà più". L'app lo scrive così.

## Accesso con Google da un iPhone, senza server

- `ASWebAuthenticationSession` apre la pagina di Google in un browser di sistema: Largo non vede mai la password. Con PKCE non serve nessun segreto dentro l'app. [OAuth per app native](https://developers.google.com/identity/protocols/oauth2/native-app), [ASWebAuthenticationSession](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession)
- **iloader cambia il bundle id: l'accesso dovrebbe funzionare lo stesso.** Google torna all'app con un indirizzo che nasce dal *client ID*, non dal bundle id, e iOS lo consegna alla sola sessione che l'ha aperta, senza registrarlo. Il bundle id viene controllato da Google solo se si attiva App Check, che resta spento. [Client iOS](https://support.google.com/cloud/answer/15549257). **Da provare sul telefono.**
- L'accesso resta nel Portachiavi, solo su questo iPhone. Se installi Largo firmandolo con un Apple ID diverso, va rifatto.
- Cambiando la password di Google, l'accesso a Gmail decade e va rifatto. Decade anche dopo sei mesi senza uso. [Scadenza dei token](https://developers.google.com/identity/protocols/oauth2#expiration)
- Le app native non possono aggiungere permessi un po' per volta: Gmail e Drive si collegano quindi **separatamente**, ognuno con il suo permesso.

## Google Drive

- **Permesso:** `drive`. Per guardare basterebbe `drive.metadata.readonly`, ma per cestinare un file non creato da Largo la documentazione indica solo `drive`. [files.trash](https://developers.google.com/workspace/drive/api/reference/rest/v2/files/trash), [ambiti Drive](https://developers.google.com/workspace/drive/api/guides/api-specific-auth)
- **Spazio:** `storageQuota` dà totale, usato, usato da Drive e usato dal cestino, in byte. [about](https://developers.google.com/workspace/drive/api/reference/rest/v3/about)
- **Peso vero:** `quotaBytesUsed` è lo spazio che il file toglie davvero ai tuoi 15 GB, versioni precedenti comprese. [files](https://developers.google.com/workspace/drive/api/reference/rest/v3/files)
- **Doppioni esatti senza scaricare niente:** Drive fornisce già `sha256Checksum` e `md5Checksum`. Documenti, Fogli e Presentazioni di Google non li hanno, quindi non si confrontano.
- **Mai aperti:** `viewedByMeTime` manca se non hai mai aperto il file. Largo lo combina con la data di modifica: vecchi vuol dire fermi da più di un anno per tutte e due.
- **Solo file tuoi** (`ownedByMe`, `canTrash`): quelli degli altri non occupano il tuo spazio. Un file tuo condiviso con altri si segnala, perché sparirebbe anche per loro.
- **Cestino:** 30 giorni per ripensarci. Anche qui lo spazio si libera quando il cestino si svuota. [Cestino di Drive](https://developers.google.com/workspace/drive/api/guides/delete)
- **Velocità:** un elenco restituisce fino a 1.000 file con tutti i dati. Pochi secondi anche per decine di migliaia di file.

## iCloud Drive

- iOS apre a un'app solo le cartelle scelte dall'utente, con tutto quello che contengono, e ricorda la scelta. [Accesso alle cartelle](https://developer.apple.com/documentation/uikit/providing-access-to-directories)
- **Eliminare:** `trashItem` sposta in Eliminati di recente. Apple avverte che `removeItem` su iCloud è definitivo. La prima versione di Largo lo usava come ripiego quando il cestino non rispondeva: qui quel ripiego **non c'è più**. [Ridurre lo spazio usato](https://developer.apple.com/documentation/xcode/reducing-your-app-s-disk-usage)
- **Dove il cestino c'è:** chiesto a iOS 27 nel simulatore. In "Su iPhone" il file va in Eliminati di recente; nelle cartelle private delle app iOS rifiuta (errore 3328). In quel caso Largo lascia il file dov'è e lo dice.
- **Lasciare solo su iCloud:** `evictUbiquitousItem` toglie la copia dal telefono e lascia quella su iCloud. Si usa solo se il file risulta già caricato. Libera l'iPhone, non iCloud. [evictUbiquitousItem](https://developer.apple.com/documentation/foundation/filemanager/evictubiquitousitem(at:))
- Il simulatore non ha iCloud: qui la prova vera si può fare solo sul telefono.

## Posta iCloud

Apple la apre alle app con IMAP (`imap.mail.me.com`, porta 993) e una password per app. Quella password dà accesso completo alla posta, compresa l'eliminazione definitiva, e può servire anche per calendari e contatti. È il contrario dei permessi minimi, e IMAP va scritto da zero. **Si può, ma non in questa versione.** [Impostazioni IMAP](https://support.apple.com/en-us/102525), [password per app](https://support.apple.com/en-us/102654)

## Google Foto

Dal 31 marzo 2025 Google ha tolto gli ambiti che aprivano tutta la libreria: un'app può gestire solo ciò che ha caricato lei. Nessuna app può quindi trovare o eliminare i doppioni di Google Foto. **Non si fa.** [Novità di Google Foto](https://developers.google.com/photos/support/updates)

## Che cosa serve da te

Un solo passaggio, quando il codice sarà pronto e solo dopo il tuo sì: creare il progetto Google **Personal**, accettare le condizioni di Google e attivare Gmail API e Drive API. Password e codici li inserisci tu. Fino ad allora l'app si prova con una casella e un Drive finti.
