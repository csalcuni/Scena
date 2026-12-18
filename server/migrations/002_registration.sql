-- Scena - registrazione self-service con codice OTP via email
--
-- Un solo codice in attesa per email (la chiave primaria è l'email): una nuova
-- richiesta sovrascrive il precedente. La riga utente nasce solo quando il
-- codice viene confermato, quindi `scena.users` contiene solo account
-- verificati.
--
-- Del codice OTP si salva solo l'hash (scrypt), mai il codice in chiaro.
-- Idempotente: si può rieseguire senza perdere dati.

create table if not exists scena.registration_codes (
  email         text primary key,
  password_hash text not null,
  code_hash     text not null,
  attempts      integer not null default 0,
  sent_at       timestamptz not null default now(),
  expires_at    timestamptz not null,
  created_at    timestamptz not null default now(),
  constraint registration_codes_email_trimmed check (email = btrim(email)),
  constraint registration_codes_email_shape check (position('@' in email) > 1),
  constraint registration_codes_attempts_non_negative check (attempts >= 0),
  constraint registration_codes_expiry_after_sent check (expires_at > sent_at)
);

-- Pulizia opportunistica delle richieste scadute.
create index if not exists registration_codes_expiry_key
  on scena.registration_codes (expires_at);
