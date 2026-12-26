# Scena — backend

Backend Node del progetto: autenticazione, libreria condivisa su Postgres
(Supabase) e proxy TMDB con cache. Sostituisce, per la app, sia
`tool/tmdb_proxy.js` sia il database Drift locale.

Nessun framework: `node:http` come il proxy esistente. Una sola dipendenza,
`pg`.

## Setup

```bash
cd server
npm install

# nella radice del progetto, in .env
#   DATABASE_URL=postgres://...   (usa la Session pooler di Supabase, porta 5432)

npm run migrate              # applica server/migrations/*.sql
npm run create-user -- tu@example.com 'password-lunga'
npm start                    # in ascolto su 0.0.0.0:8788
```

`create-user` stampa l'id e, se non passi la password, ne genera una: resta
utile per creare un amministratore o un account di test, ma dall'app ci si può
anche registrare da soli (email + password + codice OTP). Insieme all'utente
vengono create la riga `user_preferences` e la lista di default "Da vedere".

Se `npm run migrate` o `create-user` restano in timeout, la rete sta
bloccando la porta TCP 5432 verso Supabase: serve una rete (o VPN) che la
consenta. La porta 443 da sola non basta per il database.

`npm run migrate` è idempotente e registra i file applicati in
`scena.schema_migrations`; se modifichi un file già applicato si ferma e ti
chiede una nuova migrazione.

## Client Flutter

Con `SCENA_API_BASE_URL` l'app usa i repository HTTP del backend e mostra la
schermata di accesso:

```bash
# Web (backend su localhost:8788)
tool/run_web.sh --dart-define=SCENA_API_BASE_URL=http://localhost:8788

# Telefono sulla LAN (backend avviato con SCENA_API_HOST=0.0.0.0)
flutter run --dart-define=SCENA_API_BASE_URL=http://192.168.1.10:8788
```

Accedi con un utente creato da `create-user` oppure registrati dalla schermata
di accesso ("Registrati"). Senza la variabile l'app continua a usare Drift in
locale; è la modalità transitoria finché il vecchio archivio non viene
rimosso.

### Email e codici OTP

La registrazione invia un codice a 6 cifre valido 10 minuti (max 5 tentativi,
reinviabile). L'invio passa da Resend (`POST https://api.resend.com/emails`)
tramite `sendOtpEmail` in `server/src/mail.js`: servono `RESEND_API_KEY` e
`MAIL_FROM` nel `.env` (es. `Scena <noreply@scena.mov>`), con dominio
verificato su Resend (record DKIM, SPF CNAME e DMARC nel DNS). Senza queste
variabili il codice viene stampato nei log del backend (`[mail] codice OTP per
...`), comodo in sviluppo. Il flusso di registrazione non cambia.

Su iOS in sviluppo usa un hostname locale (per esempio
`http://nome-del-mac.local:8788`): `NSAllowsLocalNetworking` copre i domini
locali, non gli indirizzi IP nudi. Android in debug accetta HTTP in chiaro.

### Smoke test dal client

Con il backend attivo e un utente di test:

```bash
cd server
npm run create-user -- e2e@scena.test 'password-lunga'
cd ..
E2E_EMAIL=e2e@scena.test E2E_PASSWORD='password-lunga' \
  E2E_API_BASE=http://127.0.0.1:8788 flutter test test/e2e_smoke_test.dart
```

Senza `E2E_EMAIL`/`E2E_PASSWORD` il test viene saltato. Usa e poi cancella le
proprie voci, ma è meglio un account dedicato.

## Endpoint

| Metodo | Rotta | Auth | Note |
| --- | --- | --- | --- |
| GET | `/v1/health` | no | stato servizio, database, TMDB e mail configurati |
| POST | `/v1/auth/login` | no | `{email, password}` → `{token, expiresAt, user}` |
| POST | `/v1/auth/register` | no | `{email, password}` → `202`; invia l'OTP, `409 email_already_registered` |
| POST | `/v1/auth/resend-code` | no | `{email}` → `202`; reinvia l'OTP se c'è una richiesta in attesa |
| POST | `/v1/auth/verify-registration` | no | `{email, code}` → `{token, expiresAt, user}` (login automatico) |
| GET | `/v1/auth/me` | sì | utente della sessione |
| POST | `/v1/auth/logout` | sì | revoca il token, `204` |
| GET | `/v1/tmdb/*` | sì | stesse rotte del proxy, con cache |
| GET | `/v1/library` | sì | `{entries, lists}` — il payload di una schermata |
| POST | `/v1/library` | sì | `{media, status?, listIds?, currentSeason?, currentEpisode?}` → `201`; se il titolo c'è già, `409 already_in_library` con la entry |
| PATCH | `/v1/entries/:id` | sì | voto, nota, tag, progresso, `listIds`. **Non** lo stato |
| DELETE | `/v1/entries/:id` | sì | `204`, oppure `404` se non c'è più |
| POST | `/v1/entries/:id/status` | sì | `{status, note?}` — registra l'evento (`started`/`resumed`/`paused`/`completed`/`abandoned`) |
| POST | `/v1/entries/:id/progress` | sì | `{season, episode}` — segna l'episodio visto e avanza al successivo |
| POST | `/v1/entries/:id/events` | sì | evento esplicito |
| GET | `/v1/entries/:id/events` | sì | storia di visione |
| GET | `/v1/lists` | sì | crea la lista di default se manca |
| POST | `/v1/lists` | sì | `{name}` → `201`, `409 list_name_taken` |
| PATCH | `/v1/lists/:id` | sì | rinomina; la default non si tocca (`400`) |
| DELETE | `/v1/lists/:id` | sì | riassegna le entry alla default; la default non si elimina (`400`) |
| GET | `/v1/preferences` | sì | crea la riga di default se manca |
| PUT | `/v1/preferences` | sì | sostituzione completa |
| GET | `/v1/suggestions/dismissed` | sì | elenco scarti |
| POST | `/v1/suggestions/dismissed` | sì | idempotente su `(utente, titolo)` |
| DELETE | `/v1/suggestions/dismissed` | sì | svuota, `204` |

`status` non si cambia con `PATCH`: la rotta dedicata esiste perché un cambio di
stato produce un evento nella storia di visione, e il server non deve indovinarlo
confrontando valori.


Rotte TMDB ammesse: `search/movie`, `search/tv`, `discover/movie`,
`discover/tv`, `movie/:id`, `tv/:id`, `genre/:type/list`, `configuration`.
I parametri di query consentiti sono gli stessi del proxy.

Auth: header `Authorization: Bearer <token>`. Il token è opaco (32 byte
casuali); in database c'è solo il suo sha256, quindi un token revocato smette
di funzionare subito.

## Cache TMDB

| Stato | Quando | Header |
| --- | --- | --- |
| `hit` | risposta in cache più giovane del TTL | `X-Cache: hit` |
| `miss` | cache assente o scaduta, upstream ok | `X-Cache: miss` |
| `stale` | upstream 5xx/timeout con cache scaduta disponibile | `X-Cache: stale` |

La cache vive in `scena.tmdb_cache` ed è condivisa da tutti gli utenti: il
contenuto non dipende da chi chiede. Chiave = percorso + soli parametri
consentiti, ordinati (così l'ordine della query string è irrilevante).

## Configurazione

Tutto in `.env` alla radice del progetto, condiviso col proxy. Il server usa
prefissi propri per non collidere con `PORT`/`HOST`/`ALLOWED_ORIGIN` del proxy.

| Variabile | Default | Note |
| --- | --- | --- |
| `DATABASE_URL` | — | obbligatoria |
| `SCENA_API_HOST` | `0.0.0.0` | necessario per il telefono sulla LAN |
| `SCENA_API_PORT` | `8788` | |
| `SCENA_API_ALLOWED_ORIGINS` | `http://localhost:8080,http://127.0.0.1:8080` | CORS |
| `SCENA_SESSION_TTL_DAYS` | `30` | |
| `SCENA_DB_POOL_SIZE` | `5` | |
| `SCENA_TMDB_CACHE_TTL_MINUTES` | `360` | ricerca e scoperta |
| `SCENA_TMDB_DETAIL_CACHE_TTL_MINUTES` | `1440` | dettagli, generi, configurazione |
| `TMDB_BEARER_TOKEN` / `TMDB_API_KEY` | — | condivise col proxy |
| `RESEND_API_KEY` | — | API key Resend (Sending access); senza chiave l'OTP finisce nei log |
| `MAIL_FROM` | — | mittente verificato su Resend, es. `Scena <noreply@scena.mov>` |

## Sicurezza

- Lo schema `scena` non è esposto da PostgREST; RLS è attiva senza policy e i
  grant ad `anon`/`authenticated` sono revocati. Il backend si connette col
  ruolo owner, che non è soggetto a RLS.
- Ogni query filtra per `user_id`; le tabelle figlie usano chiavi esterne
  composte `(id, user_id)`, quindi il database rifiuta collegamenti tra utenti
  diversi.
- HTTP in chiaro va bene solo in sviluppo sulla LAN. Prima di esporre il
  servizio: TLS, rate limit sul login, backup.
- Il proxy TMDB del backend richiede il token: non è un relay aperto.

## Test

```bash
npm test        # unit test, nessun database richiesto

# test di integrazione delle rotte (20 test) contro un Postgres reale:
TEST_DATABASE_URL='postgres://…' npm test
```

Senza `TEST_DATABASE_URL` i test di integrazione vengono saltati. Coprono:
aggiunta e doppia aggiunta, eventi di stato e di progresso, `PATCH` con
azzera-voto, liste (duplicati, default protetta, riassegnazione all'eliminazione),
preferenze, scarti idempotenti, isolamento fra utenti.

