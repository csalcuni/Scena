'use strict';

/**
 * Liste personali.
 *
 * Regole riprese dal repository Drift:
 *  - esiste sempre una lista di default "Da vedere" (non rinominabile, non
 *    eliminabile);
 *  - un titolo senza liste non resta orfano: va nella lista di default;
 *  - nomi unici per utente, senza distinzione fra maiuscole e spazi esterni.
 */

const { query, withTransaction } = require('../db');
const { badRequest, conflict } = require('../errors');
const { listJson } = require('../mappers');

const DEFAULT_LIST_NAME = 'Da vedere';
const MAX_NAME_LENGTH = 60;

async function ensureDefault(executor, userId) {
  await executor.query(
    `insert into scena.library_lists (user_id, name, is_default)
     values ($1, $2, true)
     on conflict do nothing`,
    [userId, DEFAULT_LIST_NAME],
  );

  const result = await executor.query(
    `select * from scena.library_lists
      where user_id = $1 and is_default
      order by created_at
      limit 1`,
    [userId],
  );
  return result.rows[0];
}

async function all(userId) {
  await ensureDefault({ query }, userId);
  const result = await query(
    `select * from scena.library_lists
      where user_id = $1
      order by is_default desc, lower(name)`,
    [userId],
  );
  return result.rows.map(listJson);
}

async function byId(executor, userId, listId) {
  const result = await executor.query(
    'select * from scena.library_lists where user_id = $1 and id = $2',
    [userId, listId],
  );
  return result.rows[0] ?? null;
}

/** Id delle liste richieste che appartengono davvero all'utente. */
async function resolveOwnedIds(executor, userId, listIds) {
  if (listIds.length === 0) return [];
  const result = await executor.query(
    'select id from scena.library_lists where user_id = $1 and id = any($2::uuid[])',
    [userId, listIds],
  );
  return result.rows.map((row) => row.id);
}

/** Sostituisce le liste di una entry. Vuoto = lista di default, mai orfano. */
async function setEntryLists(executor, userId, entryId, listIds) {
  const owned = await resolveOwnedIds(executor, userId, listIds);
  const target = owned.length > 0 ? owned : [(await ensureDefault(executor, userId)).id];

  await executor.query(
    'delete from scena.library_list_entries where user_id = $1 and library_entry_id = $2',
    [userId, entryId],
  );
  await executor.query(
    `insert into scena.library_list_entries (user_id, list_id, library_entry_id)
     select $1, list_id, $3 from unnest($2::uuid[]) as list_id
     on conflict do nothing`,
    [userId, target, entryId],
  );
}

async function create(userId, name) {
  const normalized = normalizeName(name);

  try {
    return await withTransaction(async (client) => {
      await ensureDefault(client, userId);
      const result = await client.query(
        `insert into scena.library_lists (user_id, name)
         values ($1, $2)
         returning *`,
        [userId, normalized],
      );
      return listJson(result.rows[0]);
    });
  } catch (error) {
    throw mapUniqueViolation(error);
  }
}

async function rename(userId, listId, name) {
  const normalized = normalizeName(name);

  try {
    return await withTransaction(async (client) => {
      const existing = await byId(client, userId, listId);
      if (!existing) return null;
      if (existing.is_default) {
        throw badRequest('La lista predefinita non può essere rinominata.');
      }
      const result = await client.query(
        `update scena.library_lists
            set name = $3
          where user_id = $1 and id = $2
          returning *`,
        [userId, listId, normalized],
      );
      return listJson(result.rows[0]);
    });
  } catch (error) {
    throw mapUniqueViolation(error);
  }
}

/** Elimina la lista; i titoli che restano senza liste tornano in quella di default. */
async function remove(userId, listId) {
  return withTransaction(async (client) => {
    const existing = await byId(client, userId, listId);
    if (!existing) return false;
    if (existing.is_default) {
      throw badRequest('La lista predefinita non può essere eliminata.');
    }

    const entries = await client.query(
      'select library_entry_id from scena.library_list_entries where user_id = $1 and list_id = $2',
      [userId, listId],
    );

    await client.query(
      'delete from scena.library_lists where user_id = $1 and id = $2',
      [userId, listId],
    );

    const defaultList = await ensureDefault(client, userId);
    for (const row of entries.rows) {
      await client.query(
        `insert into scena.library_list_entries (user_id, list_id, library_entry_id)
         select $1, $2, $3
          where not exists (
            select 1 from scena.library_list_entries
             where user_id = $1 and library_entry_id = $3
          )`,
        [userId, defaultList.id, row.library_entry_id],
      );
    }

    return true;
  });
}

function normalizeName(value) {
  const name = String(value ?? '').trim().replace(/\s+/g, ' ');
  if (name.length === 0) throw badRequest('Il nome della lista è obbligatorio.');
  if (name.length > MAX_NAME_LENGTH) {
    throw badRequest(`Il nome della lista supera i ${MAX_NAME_LENGTH} caratteri.`);
  }
  return name;
}

function mapUniqueViolation(error) {
  if (error && error.code === '23505') {
    return conflict('Esiste già una lista con questo nome.', { code: 'list_name_taken' });
  }
  return error;
}

module.exports = {
  DEFAULT_LIST_NAME,
  all,
  byId,
  create,
  ensureDefault,
  remove,
  rename,
  resolveOwnedIds,
  setEntryLists,
};
