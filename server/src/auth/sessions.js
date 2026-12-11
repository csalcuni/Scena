'use strict';

/**
 * Sessioni con token opaco.
 *
 * In tabella finisce solo lo sha256 del token: chi legge il database non può
 * impersonare nessuno, e un token revocato smette di funzionare subito (cosa
 * che un JWT non permette senza una blacklist).
 */

const crypto = require('node:crypto');

const { config } = require('../config');
const { query, one } = require('../db');
const { unauthorized } = require('../errors');

const TOUCH_INTERVAL_MS = 5 * 60 * 1000;

function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

async function createSession(userId) {
  const token = crypto.randomBytes(32).toString('base64url');
  const expiresAt = new Date(
    Date.now() + config.sessionTtlDays * 24 * 60 * 60 * 1000,
  );

  await query(
    'insert into scena.sessions (user_id, token_hash, expires_at) values ($1, $2, $3)',
    [userId, hashToken(token), expiresAt],
  );

  return { token, expiresAt };
}

/**
 * Risolve il token in un utente. Lancia 401 se il token è assente, scaduto o
 * revocato. `last_used_at` viene aggiornato al massimo ogni 5 minuti.
 */
async function requireSession(token) {
  if (!token) throw unauthorized();

  const row = await one(
    `select s.id as session_id,
            s.last_used_at,
            u.id as user_id,
            u.email,
            u.created_at
       from scena.sessions s
       join scena.users u on u.id = s.user_id
      where s.token_hash = $1
        and s.revoked_at is null
        and s.expires_at > now()`,
    [hashToken(token)],
  );

  if (!row) throw unauthorized('Sessione non valida o scaduta.');

  if (!row.last_used_at || Date.now() - row.last_used_at.getTime() > TOUCH_INTERVAL_MS) {
    query('update scena.sessions set last_used_at = now() where id = $1', [
      row.session_id,
    ]).catch((error) => {
      console.error('[auth] aggiornamento di last_used_at fallito:', error.message);
    });
  }

  return {
    sessionId: row.session_id,
    user: { id: row.user_id, email: row.email, createdAt: row.created_at },
  };
}

async function revokeSession(token) {
  if (!token) return;
  await query(
    `update scena.sessions
        set revoked_at = now()
      where token_hash = $1
        and revoked_at is null`,
    [hashToken(token)],
  );
}

/** Pulizia opportunistica delle sessioni scadute, fatta al login. */
async function pruneExpiredSessions() {
  await query('delete from scena.sessions where expires_at < now()');
}

module.exports = {
  createSession,
  requireSession,
  revokeSession,
  pruneExpiredSessions,
  hashToken,
};
