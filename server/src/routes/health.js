'use strict';

/** `GET /v1/health` — stato del servizio, senza autenticazione. */

const { version } = require('../../package.json');
const { ping } = require('../db');
const { hasMailProvider, hasTmdbCredentials } = require('../config');
const { sendJson } = require('../http/respond');

async function health({ response }) {
  let database = 'ok';
  try {
    await ping();
  } catch (error) {
    database = 'error';
    console.error('[health] database non raggiungibile:', error.message);
  }

  sendJson(response, database === 'ok' ? 200 : 503, {
    status: database === 'ok' ? 'ok' : 'degraded',
    version,
    database,
    tmdbConfigured: hasTmdbCredentials(),
    mailConfigured: hasMailProvider(),
    uptimeSeconds: Math.round(process.uptime()),
  });
}

module.exports = { health };
