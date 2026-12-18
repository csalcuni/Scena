'use strict';

/**
 * Autenticazione: login con email + password, token opaco in `sessions`
 * e registrazione self-service con codice OTP via email.
 *
 * La registrazione crea la riga utente solo alla conferma del codice: chi non
 * conferma resta in `registration_codes`, che viene ripulita alla scadenza.
 */

const crypto = require('node:crypto');

const { one, query, withTransaction } = require('../db');
const {
  assertPassword,
  hashOtp,
  hashPassword,
  verifyOtp,
  verifyPassword,
} = require('../auth/passwords');
const {
  createSession,
  pruneExpiredSessions,
  requireSession,
  revokeSession,
} = require('../auth/sessions');
const rateLimit = require('../auth/rate_limit');
const mail = require('../mail');
const {
  badRequest,
  conflict,
  invalidCredentials,
  tooManyRequests,
} = require('../errors');
const {
  bearerToken,
  readJson,
  sendJson,
  sendNoContent,
} = require('../http/respond');

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const OTP_TTL_MS = 10 * 60 * 1000;
const OTP_MAX_ATTEMPTS = 5;
const OTP_LENGTH = 6;
const WINDOW_15_MINUTES = 15 * 60 * 1000;
const WINDOW_1_HOUR = 60 * 60 * 1000;
const DEFAULT_LIST_NAME = 'Da vedere';

const INVALID_CODE = 'Codice non valido o scaduto. Richiedine uno nuovo.';

async function login({ request, response }) {
  const body = await readJson(request);
  const email = normalizeEmail(body.email);
  const password = typeof body.password === 'string' ? body.password : '';

  if (!email || !password) {
    throw badRequest('Email e password sono obbligatorie.');
  }

  const user = await one(
    'select id, email, password_hash, created_at from scena.users where lower(email) = $1',
    [email],
  );

  // Messaggio identico per utente inesistente e password sbagliata: non
  // riveliamo quali email sono registrate.
  if (!user || !(await verifyPassword(password, user.password_hash))) {
    throw invalidCredentials();
  }

  const session = await createSession(user.id);

  pruneExpiredSessions().catch((error) => {
    console.error('[auth] pulizia sessioni fallita:', error.message);
  });

  sendJson(response, 200, {
    token: session.token,
    expiresAt: session.expiresAt.toISOString(),
    user: { id: user.id, email: user.email },
  });
}

/**
 * Primo passo della registrazione: valida i dati, salva la richiesta in attesa
 * e "invia" il codice OTP. Una seconda richiesta per la stessa email sostituisce
 * il codice precedente.
 */
async function register({ request, response }) {
  const body = await readJson(request);
  const email = normalizeEmail(body.email);
  const password = typeof body.password === 'string' ? body.password : '';

  if (!EMAIL_PATTERN.test(email)) {
    throw badRequest('Inserisci un’email valida.');
  }
  if (!password) {
    throw badRequest('Inserisci la password.');
  }
  try {
    assertPassword(password);
  } catch (error) {
    throw badRequest(error.message);
  }

  enforceOtpLimits(request, email);

  const existing = await one('select id from scena.users where lower(email) = $1', [
    email,
  ]);
  if (existing) {
    // Scelta di prodotto: qui l'errore è esplicito, a differenza del login.
    throw conflict('Esiste già un account con questa email.', {
      code: 'email_already_registered',
    });
  }

  const passwordHash = await hashPassword(password);
  await storePendingRegistration(email, passwordHash);

  sendJson(response, 202, {
    message: 'Ti abbiamo inviato un codice di conferma.',
  });
}

/**
 * Reinvia il codice per una registrazione già iniziata. Risposta sempre
 * generica: non rivela se l'email è in attesa. Condivide i limiti con
 * `register`.
 */
async function resendCode({ request, response }) {
  const body = await readJson(request);
  const email = normalizeEmail(body.email);

  if (!EMAIL_PATTERN.test(email)) {
    throw badRequest('Inserisci un’email valida.');
  }

  enforceOtpLimits(request, email);

  const pending = await one(
    'select email from scena.registration_codes where email = $1 and expires_at > now()',
    [email],
  );
  if (pending) {
    const code = generateOtp();
    await query(
      `update scena.registration_codes
          set code_hash = $2, attempts = 0, sent_at = now(), expires_at = $3
        where email = $1`,
      [email, await hashOtp(code), expiresAt()],
    );
    await mail.sendOtpEmail({ email, code });
  }

  sendJson(response, 202, {
    message: 'Se l’email è in attesa di conferma, ti abbiamo inviato un nuovo codice.',
  });
}

/**
 * Secondo passo: conferma il codice. In caso di successo crea utente,
 * preferenze e lista di default, cancella la richiesta in attesa e apre la
 * sessione (login automatico, stessa risposta del login).
 */
async function verifyRegistration({ request, response }) {
  const body = await readJson(request);
  const email = normalizeEmail(body.email);
  const code = typeof body.code === 'string' ? body.code.trim() : '';

  if (!email || !code) {
    throw badRequest('Email e codice sono obbligatori.');
  }

  const ipLimit = rateLimit.consume(`verify:ip:${clientIp(request)}`, {
    limit: 20,
    windowMs: WINDOW_15_MINUTES,
  });
  if (!ipLimit.allowed) throw rateLimited(ipLimit);

  const pending = await one(
    `select email, password_hash, code_hash, attempts, expires_at
       from scena.registration_codes
      where email = $1`,
    [email],
  );

  if (!pending || pending.expires_at.getTime() <= Date.now()) {
    if (pending) {
      await query('delete from scena.registration_codes where email = $1', [email]);
    }
    throw badRequest(INVALID_CODE);
  }
  if (pending.attempts >= OTP_MAX_ATTEMPTS) {
    throw tooManyRequests('Troppi tentativi. Richiedi un nuovo codice.');
  }
  if (!(await verifyOtp(code, pending.code_hash))) {
    await query(
      'update scena.registration_codes set attempts = attempts + 1 where email = $1',
      [email],
    );
    throw badRequest(INVALID_CODE);
  }

  const user = await withTransaction(async (client) => {
    // La cancellazione "rivendica" la richiesta: due conferme concorrenti non
    // possono creare due utenti.
    const removed = await client.query(
      'delete from scena.registration_codes where email = $1 returning password_hash',
      [email],
    );
    if (removed.rowCount === 0) return null;

    const inserted = await client.query(
      'insert into scena.users (email, password_hash) values ($1, $2) returning id, email',
      [email, removed.rows[0].password_hash],
    );
    const created = inserted.rows[0];

    await client.query(
      'insert into scena.user_preferences (user_id) values ($1) on conflict do nothing',
      [created.id],
    );
    await client.query(
      `insert into scena.library_lists (user_id, name, is_default)
       values ($1, $2, true)
       on conflict do nothing`,
      [created.id, DEFAULT_LIST_NAME],
    );
    return created;
  });

  if (!user) {
    throw badRequest(INVALID_CODE);
  }

  const session = await createSession(user.id);
  pruneExpiredSessions().catch((error) => {
    console.error('[auth] pulizia sessioni fallita:', error.message);
  });

  sendJson(response, 200, {
    token: session.token,
    expiresAt: session.expiresAt.toISOString(),
    user: { id: user.id, email: user.email },
  });
}

async function me({ request, response }) {
  const session = await requireSession(bearerToken(request));
  sendJson(response, 200, { user: session.user });
}

async function logout({ request, response }) {
  const token = bearerToken(request);
  await requireSession(token);
  await revokeSession(token);
  sendNoContent(response);
}

/** Limiti condivisi da registrazione e reinvio: per email e per IP. */
function enforceOtpLimits(request, email) {
  const emailLimit = rateLimit.consume(`otp:email:${email}`, {
    limit: 3,
    windowMs: WINDOW_15_MINUTES,
  });
  if (!emailLimit.allowed) throw rateLimited(emailLimit);

  const ipLimit = rateLimit.consume(`otp:ip:${clientIp(request)}`, {
    limit: 20,
    windowMs: WINDOW_1_HOUR,
  });
  if (!ipLimit.allowed) throw rateLimited(ipLimit);
}

function rateLimited({ retryAfterMs }) {
  const retryAfterSeconds = Math.max(1, Math.ceil(retryAfterMs / 1000));
  return tooManyRequests(
    `Troppe richieste. Riprova fra ${retryAfterSeconds} secondi.`,
    { retryAfterSeconds },
  );
}

async function storePendingRegistration(email, passwordHash) {
  const code = generateOtp();
  await query(
    `insert into scena.registration_codes
       (email, password_hash, code_hash, attempts, sent_at, expires_at)
     values ($1, $2, $3, 0, now(), $4)
     on conflict (email) do update
       set password_hash = excluded.password_hash,
           code_hash = excluded.code_hash,
           attempts = 0,
           sent_at = now(),
           expires_at = excluded.expires_at`,
    [email, passwordHash, await hashOtp(code), expiresAt()],
  );

  await mail.sendOtpEmail({ email, code });

  query('delete from scena.registration_codes where expires_at < now()').catch(
    (error) => {
      console.error('[auth] pulizia registrazioni scadute fallita:', error.message);
    },
  );
}

function expiresAt() {
  return new Date(Date.now() + OTP_TTL_MS);
}

function generateOtp() {
  return crypto
    .randomInt(0, 10 ** OTP_LENGTH)
    .toString()
    .padStart(OTP_LENGTH, '0');
}

function clientIp(request) {
  return request.socket?.remoteAddress ?? 'unknown';
}

function normalizeEmail(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

module.exports = {
  login,
  register,
  resendCode,
  verifyRegistration,
  me,
  logout,
};
