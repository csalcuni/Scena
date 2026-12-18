'use strict';

/**
 * Composizione del server HTTP: CORS, router, gestione degli errori.
 * Nessun framework: `node:http`, come il proxy TMDB.
 */

const http = require('node:http');

const { AppError } = require('./errors');
const { applyCors, sendJson } = require('./http/respond');
const { createRouter } = require('./http/router');
const { health } = require('./routes/health');
const auth = require('./routes/auth');
const library = require('./routes/library');
const lists = require('./routes/lists');
const preferences = require('./routes/preferences');
const dismissed = require('./routes/dismissed');
const { tmdbProxy } = require('./routes/tmdb');

function buildRouter() {
  const router = createRouter();
  router.add('GET', '/v1/health', health);
  router.add('POST', '/v1/auth/login', auth.login);
  router.add('POST', '/v1/auth/register', auth.register);
  router.add('POST', '/v1/auth/resend-code', auth.resendCode);
  router.add('POST', '/v1/auth/verify-registration', auth.verifyRegistration);
  router.add('GET', '/v1/auth/me', auth.me);
  router.add('POST', '/v1/auth/logout', auth.logout);

  router.add('GET', '/v1/library', library.getAll);
  router.add('POST', '/v1/library', library.add);
  router.add('PATCH', '/v1/entries/:id', library.patch);
  router.add('DELETE', '/v1/entries/:id', library.remove);
  router.add('POST', '/v1/entries/:id/status', library.changeStatus);
  router.add('POST', '/v1/entries/:id/progress', library.markProgress);
  router.add('POST', '/v1/entries/:id/events', library.addEvent);
  router.add('GET', '/v1/entries/:id/events', library.getEvents);

  router.add('GET', '/v1/lists', lists.getAll);
  router.add('POST', '/v1/lists', lists.create);
  router.add('PATCH', '/v1/lists/:id', lists.rename);
  router.add('DELETE', '/v1/lists/:id', lists.remove);

  router.add('GET', '/v1/preferences', preferences.get);
  router.add('PUT', '/v1/preferences', preferences.replace);

  router.add('GET', '/v1/suggestions/dismissed', dismissed.getAll);
  router.add('POST', '/v1/suggestions/dismissed', dismissed.dismiss);
  router.add('DELETE', '/v1/suggestions/dismissed', dismissed.clear);

  router.add('GET', '/v1/tmdb/*rest', tmdbProxy);
  return router;
}

function createApp() {
  const router = buildRouter();

  // Handler puro `(req, res)`: riusabile da una funzione serverless (Vercel)
  // oltre che dal server HTTP classico avviato da `src/index.js`.
  const handler = (request, response) => {
    handle(router, request, response).catch((error) => {
      fail(response, error);
    });
  };

  const server = http.createServer(handler);

  return { server, router, handler };
}

async function handle(router, request, response) {
  applyCors(request, response);

  if (request.method === 'OPTIONS') {
    response.writeHead(204);
    response.end();
    return;
  }

  let url;
  try {
    url = new URL(request.url ?? '/', `http://${request.headers.host ?? 'localhost'}`);
  } catch {
    sendJson(response, 400, { error: 'URL non valido.', code: 'validation' });
    return;
  }

  const match = router.match(request.method ?? 'GET', url.pathname);
  if (!match) {
    sendJson(response, 404, {
      error: 'Rotta non trovata.',
      code: 'not_found',
      path: url.pathname,
    });
    return;
  }

  await match.handler({
    request,
    response,
    url,
    params: match.params,
    method: request.method,
  });
}

function fail(response, error) {
  if (response.headersSent) {
    response.destroy(error);
    return;
  }

  if (error instanceof AppError) {
    sendJson(response, error.status, error.toPayload());
    return;
  }

  console.error('[server] errore non gestito:', error);
  sendJson(response, 500, {
    error: 'Errore interno del server.',
    code: 'internal_error',
  });
}

module.exports = { createApp };
