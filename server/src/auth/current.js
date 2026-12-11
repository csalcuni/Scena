'use strict';

/** Utente autenticato della richiesta corrente. */

const { requireSession } = require('./sessions');
const { bearerToken } = require('../http/respond');

async function currentUser(request) {
  const session = await requireSession(bearerToken(request));
  return session.user;
}

module.exports = { currentUser };
