'use strict';

/**
 * `GET /v1/tmdb/*` — proxy TMDB autenticato con cache su Postgres.
 *
 * Comportamento:
 *  - cache fresca  -> risposta immediata, `X-Cache: hit`
 *  - cache scaduta -> riscarica da TMDB, `X-Cache: miss`
 *  - TMDB giù      -> serve la cache scaduta se esiste, `X-Cache: stale`
 */

const {
  config,
} = require('../config');
const { AppError, notFound } = require('../errors');
const { bearerToken, sendJson } = require('../http/respond');
const { requireSession } = require('../auth/sessions');
const tmdbCache = require('../tmdb/cache');
const tmdb = require('../tmdb/client');

const DETAIL_ROUTE =
  /^(movie|tv)\/\d+$|^person\/\d+\/combined_credits$|^genre\/(movie|tv)\/list$|^configuration$/;

async function tmdbProxy({ request, response, url, params }) {
  await requireSession(bearerToken(request));

  const pathname = String(params.rest ?? '').replace(/^\/+|\/+$/g, '');
  if (!tmdb.isAllowedRoute(pathname)) {
    throw notFound('Rotta TMDB non consentita.', {
      path: pathname,
      hint: 'Il backend espone solo le rotte TMDB usate da Scena.',
    });
  }

  const key = tmdb.cacheKey(pathname, url.searchParams);
  const ttl = ttlMinutesFor(pathname);
  const cached = await tmdbCache.read(key);

  if (cached && tmdbCache.isFresh(cached.cachedAt, ttl)) {
    send(response, cached.payload, 'hit');
    return;
  }

  try {
    const payload = await tmdb.fetchJson(pathname, url.searchParams);
    try {
      await tmdbCache.write(key, payload);
    } catch (error) {
      // La cache è un'ottimizzazione: se il DB non scrive, la risposta è valida.
      console.error('[tmdb] scrittura in cache fallita:', error.message);
    }
    send(response, payload, 'miss');
  } catch (error) {
    const canServeStale =
      cached && error instanceof AppError && error.status >= 500;
    if (!canServeStale) throw error;

    console.error(
      `[tmdb] upstream non disponibile, servo cache scaduta (${key}):`,
      error.message,
    );
    send(response, cached.payload, 'stale');
  }
}

function send(response, payload, cacheStatus) {
  sendJson(response, 200, payload, { 'X-Cache': cacheStatus });
}

function ttlMinutesFor(pathname) {
  return DETAIL_ROUTE.test(pathname)
    ? config.tmdbDetailCacheTtlMinutes
    : config.tmdbCacheTtlMinutes;
}

module.exports = { tmdbProxy };
