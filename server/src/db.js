'use strict';

/**
 * Accesso a Postgres.
 *
 * Tutte le query sono scritte con lo schema esplicito (`scena.*`): il backend
 * funziona sia con la connessione diretta sia con la Session pooler di
 * Supabase, senza dipendere dal `search_path` della sessione.
 */

const { Pool, types } = require('pg');

// Tipi Postgres -> JavaScript, scelti per non sorprendere il client:
//  - `date` resta 'YYYY-MM-DD' (di default `pg` lo trasforma in Date a mezzanotte)
//  - `bigint` diventa number (gli id TMDB stanno larghi dentro 2^53)
types.setTypeParser(1082, (value) => value);
types.setTypeParser(20, (value) => Number.parseInt(value, 10));


const { config, requireDatabaseUrl } = require('./config');

let pool = null;

function getPool() {
  if (pool) return pool;

  const connectionString = requireDatabaseUrl();
  pool = new Pool({
    connectionString,
    max: config.dbPoolSize,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 10_000,
    ssl: sslOptions(connectionString),
  });

  pool.on('error', (error) => {
    console.error('[db] connessione inattiva chiusa con errore:', error.message);
  });

  return pool;
}

async function query(text, params) {
  const result = await getPool().query(text, params);
  return result;
}

async function one(text, params) {
  const result = await query(text, params);
  return result.rows[0] ?? null;
}

/**
 * Esegue `work` dentro una transazione. Se `work` lancia, viene fatto rollback:
 * serve per le scritture che toccano più tabelle (aggiunta in libreria,
 * marking di un episodio), che con la rete non devono restare a metà.
 */
async function withTransaction(work) {
  const client = await getPool().connect();
  try {
    await client.query('begin');
    const result = await work(client);
    await client.query('commit');
    return result;
  } catch (error) {
    try {
      await client.query('rollback');
    } catch (rollbackError) {
      console.error('[db] rollback fallito:', rollbackError.message);
    }
    throw error;
  } finally {
    client.release();
  }
}

async function ping() {
  await query('select 1');
}

async function close() {
  if (!pool) return;
  const current = pool;
  pool = null;
  await current.end();
}

/**
 * Supabase richiede TLS. Se la connection string dichiara già `sslmode`,
 * lasciamo decidere a `pg`; altrimenti attiviamo TLS verso host non locali.
 */
function sslOptions(connectionString) {
  if (/[?&]sslmode=/.test(connectionString)) return undefined;
  if (/(^|@|\/\/)(localhost|127\.0\.0\.1|\[::1\])[:/]/.test(connectionString)) {
    return undefined;
  }
  return { rejectUnauthorized: false };
}

module.exports = { getPool, query, one, withTransaction, ping, close };
