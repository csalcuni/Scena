'use strict';

/**
 * Suggerimenti scartati. Idempotenti su (utente, titolo): scartare due volte lo
 * stesso film aggiorna il motivo e la data, non duplica la riga.
 */

const { query } = require('../db');
const { dismissedJson } = require('../mappers');

async function all(userId) {
  const result = await query(
    `select * from scena.dismissed_suggestions
      where user_id = $1
      order by dismissed_at desc`,
    [userId],
  );
  return result.rows.map(dismissedJson);
}

async function dismiss(userId, { tmdbId, mediaType, reason }) {
  const result = await query(
    `insert into scena.dismissed_suggestions (user_id, tmdb_id, media_type, reason)
     values ($1, $2, $3, $4)
     on conflict (user_id, tmdb_id, media_type)
     do update set reason = excluded.reason, dismissed_at = now()
     returning *`,
    [userId, tmdbId, mediaType, reason],
  );
  return dismissedJson(result.rows[0]);
}

async function clear(userId) {
  const result = await query(
    'delete from scena.dismissed_suggestions where user_id = $1',
    [userId],
  );
  return result.rowCount;
}

module.exports = { all, dismiss, clear };
