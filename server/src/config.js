'use strict';

/**
 * Configurazione del backend, letta dallo stesso `.env` del proxy TMDB.
 *
 * Le variabili `PORT`, `HOST` e `ALLOWED_ORIGIN` restano del proxy: il server
 * usa il prefisso `SCENA_API_` per non pestargli i piedi (entrambi leggono lo
 * stesso file). `DATABASE_URL` è l'unica variabile obbligatoria.
 */

const path = require('node:path');

const projectRoot = path.join(__dirname, '..', '..');
loadDotEnv(path.join(projectRoot, '.env'));

const config = {
  projectRoot,
  databaseUrl: trimmed(process.env.DATABASE_URL),
  host: trimmed(process.env.SCENA_API_HOST) || '0.0.0.0',
  port: numberFrom(process.env.SCENA_API_PORT, 8788),
  allowedOrigins: listFrom(process.env.SCENA_API_ALLOWED_ORIGINS, [
    'http://localhost:8080',
    'http://127.0.0.1:8080',
  ]),
  sessionTtlDays: numberFrom(process.env.SCENA_SESSION_TTL_DAYS, 30),
  dbPoolSize: numberFrom(process.env.SCENA_DB_POOL_SIZE, 5),
  tmdbBearerToken: trimmed(process.env.TMDB_BEARER_TOKEN),
  tmdbApiKey: trimmed(process.env.TMDB_API_KEY),
  tmdbLanguage: trimmed(process.env.TMDB_LANGUAGE) || 'it-IT',
  tmdbCacheTtlMinutes: numberFrom(process.env.SCENA_TMDB_CACHE_TTL_MINUTES, 360),
  tmdbDetailCacheTtlMinutes: numberFrom(
    process.env.SCENA_TMDB_DETAIL_CACHE_TTL_MINUTES,
    1440,
  ),
  resendApiKey: trimmed(process.env.RESEND_API_KEY),
  mailFrom: trimmed(process.env.MAIL_FROM),
  userAgent: 'Scena-Server/0.1',
};

/** Errore esplicito se manca la connessione al database. */
function requireDatabaseUrl() {
  if (!config.databaseUrl) {
    throw new Error(
      'DATABASE_URL mancante: aggiungi la connection string di Supabase al file .env ' +
        '(usa la Session pooler, porta 5432).',
    );
  }
  return config.databaseUrl;
}

/** Vero se TMDB è configurato: senza credenziale il proxy risponde 503. */
function hasTmdbCredentials() {
  return Boolean(config.tmdbBearerToken || config.tmdbApiKey);
}

/**
 * Vero se l'invio email transazionale (Resend) è configurato. Senza chiave o
 * mittente l'OTP viene stampato nei log, utile in sviluppo.
 */
function hasMailProvider() {
  return Boolean(config.resendApiKey && config.mailFrom);
}

function loadDotEnv(file) {
  try {
    process.loadEnvFile(file);
  } catch {
    // Nessun .env: le variabili possono arrivare dall'ambiente.
  }
}

function trimmed(value) {
  return typeof value === 'string' ? value.trim() : '';
}

function numberFrom(value, fallback) {
  const parsed = Number.parseInt(String(value ?? '').trim(), 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

function listFrom(value, fallback) {
  const raw = trimmed(value);
  if (!raw) return fallback;
  const entries = raw
    .split(',')
    .map((entry) => entry.trim())
    .filter(Boolean);
  return entries.length > 0 ? entries : fallback;
}

module.exports = { config, requireDatabaseUrl, hasTmdbCredentials, hasMailProvider };
