'use strict';

/**
 * Autenticazione: login con email + password, token opaco in `sessions`.
 * La registrazione è chiusa: gli utenti si creano con `npm run create-user`.
 */

const { one } = require('../db');
const { verifyPassword } = require('../auth/passwords');
const {
  createSession,
  pruneExpiredSessions,
  requireSession,
  revokeSession,
} = require('../auth/sessions');
const { invalidCredentials, badRequest } = require('../errors');
const {
  bearerToken,
  readJson,
  sendJson,
  sendNoContent,
} = require('../http/respond');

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

function normalizeEmail(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

module.exports = { login, me, logout };
