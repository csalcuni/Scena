'use strict';

/**
 * Libreria: entry, storia di visione e relazioni con il catalogo media.
 *
 * Le scritture che in locale erano due operazioni separate (entry + evento)
 * qui stanno in un'unica transazione: se una fallisce, l'altra non resta
 * appesa. Semantica degli eventi ripresa dalle use case Dart
 * (`ChangeLibraryStatus`, `MarkEpisodeWatched`, `MarkWatched`).
 */

const { query, withTransaction } = require('../db');
const { badRequest, notFound } = require('../errors');
const { entryJson } = require('../mappers');
const lists = require('./lists');

const ENTRY_SELECT = `
  select e.id              as entry_id,
         e.status,
         e.personal_rating,
         e.personal_note,
         e.tags,
         e.current_season,
         e.current_episode,
         e.last_activity_at,
         e.created_at      as entry_created_at,
         e.updated_at      as entry_updated_at,
         coalesce(l.list_ids, '[]'::json) as list_ids,
         m.id              as media_id,
         m.tmdb_id         as media_tmdb_id,
         m.media_type      as media_media_type,
         m.title           as media_title,
         m.original_title  as media_original_title,
         m.poster_path     as media_poster_path,
         m.backdrop_path   as media_backdrop_path,
         m.overview        as media_overview,
         m.release_date    as media_release_date,
         m.runtime_minutes as media_runtime_minutes,
         m.genres          as media_genres,
         m.tmdb_vote_average as media_tmdb_vote_average,
         m.number_of_seasons as media_number_of_seasons,
         m.number_of_episodes as media_number_of_episodes,
         m.episode_runtime_minutes as media_episode_runtime_minutes,
         m.tv_status       as media_tv_status,
         m.is_adult        as media_is_adult,
         m.created_at      as media_created_at,
         m.updated_at      as media_updated_at
    from scena.library_entries e
    join scena.media_items m on m.id = e.media_item_id
    left join lateral (
      select json_agg(x.list_id order by x.added_at) as list_ids
        from scena.library_list_entries x
       where x.library_entry_id = e.id
    ) l on true
`;

async function listEntries(userId) {
  const result = await query(
    `${ENTRY_SELECT}
      where e.user_id = $1
      order by e.last_activity_at desc`,
    [userId],
  );
  return result.rows.map(entryJson);
}

async function findEntry(executor, userId, entryId) {
  const result = await executor.query(
    `${ENTRY_SELECT} where e.user_id = $1 and e.id = $2`,
    [userId, entryId],
  );
  return result.rows[0] ? entryJson(result.rows[0]) : null;
}

async function findEntryByMedia(executor, userId, tmdbId, mediaType) {
  const result = await executor.query(
    `${ENTRY_SELECT}
      where e.user_id = $1 and m.tmdb_id = $2 and m.media_type = $3`,
    [userId, tmdbId, mediaType],
  );
  return result.rows[0] ? entryJson(result.rows[0]) : null;
}

/**
 * Aggiunge un titolo alla libreria. Restituisce `{created: false, entry}`
 * se era già presente: il chiamante decide lo status HTTP.
 */
async function addToLibrary({
  userId,
  media,
  status,
  listIds,
  currentSeason,
  currentEpisode,
}) {
  return withTransaction(async (client) => {
    const existing = await findEntryByMedia(client, userId, media.tmdbId, media.mediaType);
    if (existing) return { created: false, entry: existing };

    const mediaRow = await upsertMedia(client, media);

    const isTv = media.mediaType === 'tv';
    const season = isTv ? currentSeason ?? 1 : currentSeason ?? null;
    const episode = isTv ? currentEpisode ?? 1 : currentEpisode ?? null;

    const inserted = await client.query(
      `insert into scena.library_entries
         (user_id, media_item_id, status, current_season, current_episode, last_activity_at)
       values ($1, $2, $3, $4, $5, now())
       returning id`,
      [userId, mediaRow.id, status, season, episode],
    );
    const entryId = inserted.rows[0].id;

    await lists.setEntryLists(client, userId, entryId, listIds);

    if (status === 'in_progress') {
      await insertEvent(client, userId, entryId, {
        eventType: 'started',
        season: isTv ? season : null,
        episode: isTv ? episode : null,
        occurredAt: new Date(),
      });
    }

    return { created: true, entry: await findEntry(client, userId, entryId) };
  });
}

/**
 * Cambia lo stato e registra l'evento corrispondente, come
 * `ChangeLibraryStatus`: in pausa -> ripresa, altrimenti avvio.
 */
async function changeStatus({ userId, entryId, status, note }) {
  return withTransaction(async (client) => {
    const current = await findEntry(client, userId, entryId);
    if (!current) throw notFound('Titolo non presente in libreria.');

    const isTv = current.media.mediaType === 'tv';
    const previous = current.status;
    const season = isTv ? current.currentSeason ?? 1 : current.currentSeason;
    const episode = isTv ? current.currentEpisode ?? 1 : current.currentEpisode;

    const updated = await client.query(
      `update scena.library_entries
          set status = $3,
              current_season = $4,
              current_episode = $5,
              personal_note = coalesce($6, personal_note),
              last_activity_at = now()
        where user_id = $1 and id = $2
        returning id`,
      [userId, entryId, status, season, episode, note ?? null],
    );
    if (updated.rowCount === 0) throw notFound('Titolo non presente in libreria.');

    const eventType = eventForStatus(status, previous);
    if (eventType) {
      await insertEvent(client, userId, entryId, {
        eventType,
        season: isTv ? season : null,
        episode: isTv ? episode : null,
        occurredAt: new Date(),
        note,
      });
    }

    return findEntry(client, userId, entryId);
  });
}

/**
 * Segna come visto l'episodio indicato e avanza al successivo, come
 * `MarkEpisodeWatched`. Solo serie.
 */
async function markProgress({ userId, entryId, season, episode }) {
  return withTransaction(async (client) => {
    const current = await findEntry(client, userId, entryId);
    if (!current) throw notFound('Titolo non presente in libreria.');
    if (current.media.mediaType !== 'tv') {
      throw badRequest('Solo le serie hanno episodi.');
    }

    await client.query(
      `update scena.library_entries
          set status = 'in_progress',
              current_season = $3,
              current_episode = $4,
              last_activity_at = now()
        where user_id = $1 and id = $2`,
      [userId, entryId, season, episode + 1],
    );

    await insertEvent(client, userId, entryId, {
      eventType: 'episode_watched',
      season,
      episode,
      occurredAt: new Date(),
    });

    return findEntry(client, userId, entryId);
  });
}

/** Evento arbitrario (es. `paused`, `resumed`, `completed` da azione esplicita). */
async function addEvent({ userId, entryId, eventType, season, episode, occurredAt, note }) {
  return withTransaction(async (client) => {
    const current = await findEntry(client, userId, entryId);
    if (!current) throw notFound('Titolo non presente in libreria.');

    const event = await insertEvent(client, userId, entryId, {
      eventType,
      season,
      episode,
      occurredAt,
      note,
    });
    return event;
  });
}

/**
 * Modifica dei dati puri. Lo stato non passa di qui: cambierebbe la storia
 * senza registrarne l'evento.
 */
async function updateEntry({ userId, entryId, patch }) {
  return withTransaction(async (client) => {
    const current = await findEntry(client, userId, entryId);
    if (!current) throw notFound('Titolo non presente in libreria.');

    const next = {
      personalRating:
        patch.personalRating === undefined ? current.personalRating : patch.personalRating,
      personalNote: patch.personalNote === undefined ? current.personalNote : patch.personalNote,
      tags: patch.tags === undefined ? current.tags : patch.tags,
      currentSeason:
        patch.currentSeason === undefined ? current.currentSeason : patch.currentSeason,
      currentEpisode:
        patch.currentEpisode === undefined ? current.currentEpisode : patch.currentEpisode,
    };

    await client.query(
      `update scena.library_entries
          set personal_rating = $3,
              personal_note = $4,
              tags = $5,
              current_season = $6,
              current_episode = $7,
              last_activity_at = now()
        where user_id = $1 and id = $2`,
      [
        userId,
        entryId,
        next.personalRating,
        next.personalNote,
        JSON.stringify(next.tags),
        next.currentSeason,
        next.currentEpisode,
      ],
    );

    if (patch.listIds !== undefined) {
      await lists.setEntryLists(client, userId, entryId, patch.listIds);
    }

    return findEntry(client, userId, entryId);
  });
}

async function deleteEntry(userId, entryId) {
  const result = await query(
    'delete from scena.library_entries where user_id = $1 and id = $2 returning id',
    [userId, entryId],
  );
  if (result.rowCount === 0) throw notFound('Titolo non presente in libreria.');
}

async function viewingEvents(userId, entryId) {
  const entry = await query(
    'select id from scena.library_entries where user_id = $1 and id = $2',
    [userId, entryId],
  );
  if (entry.rowCount === 0) throw notFound('Titolo non presente in libreria.');

  const result = await query(
    `select * from scena.viewing_events
      where user_id = $1 and library_entry_id = $2
      order by occurred_at desc, id`,
    [userId, entryId],
  );
  return result.rows;
}

// --- helper interni -------------------------------------------------------

async function insertEvent(client, userId, entryId, { eventType, season, episode, occurredAt, note }) {
  const result = await client.query(
    `insert into scena.viewing_events
       (user_id, library_entry_id, event_type, season, episode, occurred_at, note)
     values ($1, $2, $3, $4, $5, $6, $7)
     returning *`,
    [userId, entryId, eventType, season ?? null, episode ?? null, occurredAt ?? new Date(), note ?? null],
  );
  return result.rows[0];
}

function eventForStatus(status, previousStatus) {
  switch (status) {
    case 'in_progress':
      return previousStatus === 'paused' ? 'resumed' : 'started';
    case 'paused':
      return 'paused';
    case 'completed':
      return 'completed';
    case 'abandoned':
      return 'abandoned';
    default:
      return null;
  }
}

/**
 * Inserisce o aggiorna il titolo nel catalogo condiviso. I campi derivati da
 * TMDB migliorano quando arrivano valori più ricchi, ma un `null` non cancella
 * quello che c'è già.
 */
async function upsertMedia(client, media) {
  const result = await client.query(
    `insert into scena.media_items
       (tmdb_id, media_type, title, original_title, poster_path, backdrop_path,
        overview, release_date, runtime_minutes, genres, tmdb_vote_average,
        number_of_seasons, number_of_episodes, episode_runtime_minutes,
        tv_status, is_adult)
     values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)
     on conflict (tmdb_id, media_type) do update set
       title = excluded.title,
       original_title = coalesce(excluded.original_title, scena.media_items.original_title),
       poster_path = coalesce(excluded.poster_path, scena.media_items.poster_path),
       backdrop_path = coalesce(excluded.backdrop_path, scena.media_items.backdrop_path),
       overview = case when excluded.overview <> '' then excluded.overview
                       else scena.media_items.overview end,
       release_date = coalesce(excluded.release_date, scena.media_items.release_date),
       runtime_minutes = coalesce(excluded.runtime_minutes, scena.media_items.runtime_minutes),
       genres = case when jsonb_array_length(excluded.genres) > 0 then excluded.genres
                     else scena.media_items.genres end,
       tmdb_vote_average = case when excluded.tmdb_vote_average > 0 then excluded.tmdb_vote_average
                                else scena.media_items.tmdb_vote_average end,
       number_of_seasons = coalesce(excluded.number_of_seasons, scena.media_items.number_of_seasons),
       number_of_episodes = coalesce(excluded.number_of_episodes, scena.media_items.number_of_episodes),
       episode_runtime_minutes = coalesce(excluded.episode_runtime_minutes, scena.media_items.episode_runtime_minutes),
       tv_status = coalesce(excluded.tv_status, scena.media_items.tv_status),
       is_adult = excluded.is_adult
     returning id`,
    [
      media.tmdbId,
      media.mediaType,
      media.title,
      media.originalTitle ?? null,
      media.posterPath ?? null,
      media.backdropPath ?? null,
      media.overview ?? '',
      media.releaseDate ?? null,
      media.runtimeMinutes ?? null,
      JSON.stringify(media.genres ?? []),
      media.tmdbVoteAverage ?? 0,
      media.numberOfSeasons ?? null,
      media.numberOfEpisodes ?? null,
      media.episodeRuntimeMinutes ?? null,
      media.tvStatus ?? null,
      media.isAdult ?? false,
    ],
  );
  return result.rows[0];
}

module.exports = {
  addEvent,
  addToLibrary,
  changeStatus,
  deleteEntry,
  findEntry,
  findEntryByMedia,
  listEntries,
  markProgress,
  updateEntry,
  viewingEvents,
};
