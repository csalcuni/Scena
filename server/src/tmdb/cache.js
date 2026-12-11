'use strict';

/**
 * Cache delle risposte TMDB su Postgres. Era la tabella `cached_entries` di
 * Drift: ora è condivisa fra tutti gli utenti, perché il contenuto non
 * dipende da chi chiede.
 */

const { query, one } = require('../db');

async function read(cacheKey) {
  const row = await one(
    'select payload, cached_at from scena.tmdb_cache where cache_key = $1',
    [cacheKey],
  );
  return row ? { payload: row.payload, cachedAt: row.cached_at } : null;
}

async function write(cacheKey, payload) {
  await query(
    `insert into scena.tmdb_cache (cache_key, payload, cached_at)
     values ($1, $2, now())
     on conflict (cache_key)
     do update set payload = excluded.payload, cached_at = excluded.cached_at`,
    [cacheKey, payload],
  );
}

function isFresh(cachedAt, ttlMinutes) {
  if (!(cachedAt instanceof Date)) return false;
  return Date.now() - cachedAt.getTime() < ttlMinutes * 60 * 1000;
}

module.exports = { read, write, isFresh };
