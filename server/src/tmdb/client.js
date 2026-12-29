'use strict';

/**
 * Client TMDB del backend.
 *
 * Stesse rotte e stessi parametri consentiti del proxy `tool/tmdb_proxy.js`
 * (che resta in piedi finché il backend non è verificato): il backend aggiunge
 * la cache su Postgres e l'autenticazione.
 */

const {
  config,
  hasTmdbCredentials,
} = require('../config');
const {
  notFound,
  unavailable,
  upstream,
} = require('../errors');

const UPSTREAM_BASE = 'https://api.themoviedb.org/3';
const REQUEST_TIMEOUT_MS = 12_000;

const ALLOWED_ROUTES = [
  /^search\/(movie|tv)$/,
  /^discover\/(movie|tv)$/,
  /^(movie|tv)\/\d+$/,
  /^genre\/(movie|tv)\/list$/,
  /^configuration$/,
  /^person\/\d+\/combined_credits$/,
];

/** Gli stessi parametri che il proxy lascia passare all'upstream. */
const ALLOWED_QUERY = [
  'append_to_response',
  'first_air_date.gte',
  'first_air_date.lte',
  'include_adult',
  'language',
  'page',
  'primary_release_date.gte',
  'primary_release_date.lte',
  'query',
  'sort_by',
  'vote_count.gte',
  'with_origin_country',
  'without_genres',
];

function isAllowedRoute(pathname) {
  return ALLOWED_ROUTES.some((route) => route.test(pathname));
}

/**
 * Chiave di cache canonica: percorso + soli parametri consentiti, ordinati.
 * Due richieste equivalenti producono sempre la stessa chiave.
 */
function cacheKey(pathname, searchParams) {
  const query = new URLSearchParams();
  const params = Object.fromEntries(searchParams.entries());
  const language = params.language || config.tmdbLanguage;

  for (const name of [...ALLOWED_QUERY].sort()) {
    const value = name === 'language' ? language : params[name];
    if (value !== undefined && value !== '') query.set(name, value);
  }

  const suffix = query.toString();
  return suffix ? `${pathname}?${suffix}` : pathname;
}

/** Scarica il JSON da TMDB. Lancia AppError con uno status sensato. */
async function fetchJson(pathname, searchParams) {
  if (!hasTmdbCredentials()) {
    throw unavailable(
      'TMDB non configurato: imposta TMDB_BEARER_TOKEN o TMDB_API_KEY nel file .env.',
    );
  }

  const query = new URLSearchParams();
  for (const name of ALLOWED_QUERY) {
    for (const value of searchParams.getAll(name)) query.append(name, value);
  }
  if (!query.has('language')) query.set('language', config.tmdbLanguage);
  if (config.tmdbApiKey && !config.tmdbBearerToken) {
    query.set('api_key', config.tmdbApiKey);
  }

  const headers = {
    Accept: 'application/json',
    'User-Agent': config.userAgent,
  };
  if (config.tmdbBearerToken) {
    headers.Authorization = `Bearer ${config.tmdbBearerToken}`;
  }

  let response;
  try {
    response = await fetch(`${UPSTREAM_BASE}/${pathname}?${query}`, {
      headers,
      signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
    });
  } catch (error) {
    throw upstream('TMDB non raggiungibile.', { reason: error.message });
  }

  if (response.status === 401 || response.status === 403) {
    throw upstream('TMDB ha rifiutato la credenziale configurata.', {
      upstreamStatus: response.status,
    });
  }
  if (response.status === 404) {
    throw notFound('Titolo non trovato su TMDB.');
  }
  if (response.status === 429) {
    throw upstream('TMDB ha applicato un rate limit. Riprova tra poco.', {
      upstreamStatus: 429,
    });
  }
  if (!response.ok) {
    throw upstream('Risposta inattesa da TMDB.', {
      upstreamStatus: response.status,
    });
  }

  try {
    return await response.json();
  } catch (error) {
    throw upstream('TMDB ha restituito un JSON non valido.', {
      reason: error.message,
    });
  }
}

module.exports = {
  ALLOWED_QUERY,
  cacheKey,
  fetchJson,
  isAllowedRoute,
};
