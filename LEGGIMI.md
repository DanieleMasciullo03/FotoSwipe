# FotoSwipe: istruzioni (da Windows, senza Mac)

L'app mostra le tue foto una alla volta: scorri a sinistra per segnarla da eliminare, a destra per tenerla.
Alla fine vedi l'elenco, puoi ripensarci, e iOS chiede conferma prima di cancellare. Le foto eliminate restano 30 giorni in "Eliminati di recente".

## 1. Compilare l'app online (circa 15 minuti la prima volta)
1. Crea un account gratuito su github.com.
2. Crea un nuovo repository **pubblico** chiamato FotoSwipe (non contiene dati personali).
3. Carica tutti i file di questa cartella, comprese le cartelle `FotoSwipe` e `.github`
   (nel repository: Add file > Upload files, trascina tutto).
4. Vai nella scheda **Actions**, scegli **Build IPA**, premi **Run workflow**.
5. Dopo 5-10 minuti, apri l'esecuzione completata e scarica **FotoSwipe-ipa** in fondo alla pagina.
   Decomprimi lo zip: dentro c'è `FotoSwipe.ipa`.
Se la compilazione fallisce, apri il passaggio in rosso e copiami l'errore: probabilmente è una correzione di una riga.

## 2. Installarla sull'iPhone con Sideloadly (circa 15 minuti)
1. Scarica Sideloadly da sideloadly.io e installalo. Servono anche iTunes e iCloud
   scaricati dal sito di Apple (non dal Microsoft Store). Controlla i requisiti aggiornati sul sito di Sideloadly.
2. Sull'iPhone attiva la **Modalità sviluppatore**: Impostazioni > Privacy e sicurezza > Modalità sviluppatore (poi riavvia).
3. Collega l'iPhone al PC con il cavo e tocca "Autorizza".
4. Trascina `FotoSwipe.ipa` in Sideloadly, inserisci il tuo Apple ID e premi **Start**.
5. Sull'iPhone: Impostazioni > Generali > VPN e gestione dispositivi > tocca il tuo Apple ID > **Autorizza**.

## Da sapere
- Con un Apple ID gratuito l'app **scade dopo 7 giorni**: ripeti il punto 2.4 per rinnovarla. Le tue foto non vengono toccate.
- Con l'abbonamento Apple Developer (circa 99 dollari l'anno) dura molto di più e si può usare TestFlight.
- L'app non invia nulla a nessuno: legge la libreria foto solo sul telefono.
