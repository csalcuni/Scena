'use strict';

/**
 * Libreria: elenco, aggiunta, modifica, azioni che producono storia.
 *
 * `status` non si cambia con `PATCH`: usa `/entries/:id/status`, altrimenti la
 * storia di visione non saprebbe che cosa è successo.
 */

const { currentUser } = require('../auth/current');
const { badRequest } = require('../errors');
const { readJson, sendJson, sendNoContent } = require('../http/respond');
const v = require('../http/validate');
const { eventJson } = require('../mappers');
const library = require('../repositories/library');
const listsRepository = require('../repositories/lists');

const STATUSES = ['to_watch', 'in_progress', 'paused', 'completed', 'abandoned'];
const EVENT_TYPES = [
  'started',
  'episode_watched',
  'paused',
  'resumed',
  'completed',
  'abandoned',
];
const MEDIA_TYPES = ['movie', 'tv'];

async function getAll({ request, response }) {
  const user = await currentUser(request);
  const [entries, listItems] = await Promise.all([
    library.listEntries(user.id),
    listsRepository.all(user.id),
  ]);
  sendJson(response, 200, { entries, lists: listItems });
}

async function add({ request, response }) {
  const user = await currentUser(request);
  const body = await readJson(request);

  const media = parseMedia(body.media);
  const status = v.has(body, 'status')
    ? v.oneOf(body.status, STATUSES, 'status')
    : 'to_watch';
  const listIds = v.has(body, 'listIds') ? v.uuidArray(body.listIds, 'listIds') : [];
  const currentSeason = v.optionalInteger(body, 'currentSeason', { min: 1 });
  const currentEpisode = v.optionalInteger(body, 'currentEpisode', { min: 1 });

  const result = await library.addToLibrary({
    userId: user.id,
    media,
    status,
    listIds,
    currentSeason: currentSeason ?? undefined,
    currentEpisode: currentEpisode ?? undefined,
  });

  if (!result.created) {
    sendJson(response, 409, {
      error: 'Titolo già presente in libreria.',
      code: 'already_in_library',
      entry: result.entry,
    });
    return;
  }

  sendJson(response, 201, { entry: result.entry });
}

async function patch({ request, response, params }) {
  const user = await currentUser(request);
  const entryId = v.uuid(params.id, 'id');
  const body = await readJson(request);

  if (v.has(body, 'status')) {
    throw badRequest(
      'Lo stato si cambia con POST /v1/entries/:id/status, così viene registrato l’evento.',
    );
  }

  const patchData = {
    personalRating: v.optionalInteger(body, 'personalRating', { min: 1, max: 10 }),
    personalNote: v.optionalString(body, 'personalNote', { maxLength: 2000, emptyAsNull: true }),
    tags: v.has(body, 'tags') ? v.stringArray(body.tags, 'tags') : undefined,
    currentSeason: v.optionalInteger(body, 'currentSeason', { min: 1 }),
    currentEpisode: v.optionalInteger(body, 'currentEpisode', { min: 1 }),
    listIds: v.has(body, 'listIds') ? v.uuidArray(body.listIds, 'listIds') : undefined,
  };

  const entry = await library.updateEntry({ userId: user.id, entryId, patch: patchData });
  sendJson(response, 200, { entry });
}

async function remove({ request, response, params }) {
  const user = await currentUser(request);
  const entryId = v.uuid(params.id, 'id');
  await library.deleteEntry(user.id, entryId);
  sendNoContent(response);
}

async function changeStatus({ request, response, params }) {
  const user = await currentUser(request);
  const entryId = v.uuid(params.id, 'id');
  const body = await readJson(request);

  const status = v.oneOf(body.status, STATUSES, 'status');
  const note = v.optionalString(body, 'note', { maxLength: 2000, emptyAsNull: true });

  const entry = await library.changeStatus({
    userId: user.id,
    entryId,
    status,
    note: note ?? undefined,
  });
  sendJson(response, 200, { entry });
}

async function markProgress({ request, response, params }) {
  const user = await currentUser(request);
  const entryId = v.uuid(params.id, 'id');
  const body = await readJson(request);

  const season = v.requiredInteger(body, 'season', { min: 1 });
  const episode = v.requiredInteger(body, 'episode', { min: 1 });

  const entry = await library.markProgress({
    userId: user.id,
    entryId,
    season,
    episode,
  });
  sendJson(response, 200, { entry });
}

async function addEvent({ request, response, params }) {
  const user = await currentUser(request);
  const entryId = v.uuid(params.id, 'id');
  const body = await readJson(request);

  const eventType = v.oneOf(body.eventType, EVENT_TYPES, 'eventType');
  const season = v.optionalInteger(body, 'season', { min: 1 });
  const episode = v.optionalInteger(body, 'episode', { min: 1 });
  const occurredAt = v.timestampOrNow(body.occurredAt, 'occurredAt');
  const note = v.optionalString(body, 'note', { maxLength: 500, emptyAsNull: true });

  const event = await library.addEvent({
    userId: user.id,
    entryId,
    eventType,
    season: season ?? null,
    episode: episode ?? null,
    occurredAt,
    note: note ?? null,
  });
  sendJson(response, 201, { event: eventJson(event) });
}

async function getEvents({ request, response, params }) {
  const user = await currentUser(request);
  const entryId = v.uuid(params.id, 'id');
  const events = await library.viewingEvents(user.id, entryId);
  sendJson(response, 200, { events: events.map(eventJson) });
}

function parseMedia(raw) {
  const media = v.plainObject(raw, 'media');

  const genresRaw = media.genres ?? [];
  if (!Array.isArray(genresRaw)) {
    throw badRequest('Campo non valido: media.genres.', {
      field: 'media.genres',
      reason: 'deve essere una lista di generi',
    });
  }

  return {
    tmdbId: v.requiredInteger(media, 'tmdbId', { min: 1 }),
    mediaType: v.oneOf(media.mediaType, MEDIA_TYPES, 'media.mediaType'),
    title: v.requiredString(media, 'title', { maxLength: 300 }),
    originalTitle: v.optionalString(media, 'originalTitle', { maxLength: 300 }) ?? null,
    posterPath: v.optionalString(media, 'posterPath', { maxLength: 300 }) ?? null,
    backdropPath: v.optionalString(media, 'backdropPath', { maxLength: 300 }) ?? null,
    overview: v.optionalString(media, 'overview', { maxLength: 8000 }) ?? '',
    releaseDate: v.optionalDate(media, 'releaseDate') ?? null,
    runtimeMinutes: v.optionalInteger(media, 'runtimeMinutes', { min: 0 }) ?? null,
    numberOfSeasons: v.optionalInteger(media, 'numberOfSeasons', { min: 0 }) ?? null,
    numberOfEpisodes: v.optionalInteger(media, 'numberOfEpisodes', { min: 0 }) ?? null,
    episodeRuntimeMinutes:
      v.optionalInteger(media, 'episodeRuntimeMinutes', { min: 1 }) ?? null,
    tvStatus: v.optionalString(media, 'tvStatus', { maxLength: 100 }) ?? null,
    tmdbVoteAverage: optionalVoteAverage(media),
    isAdult: v.optionalBoolean(media, 'isAdult') ?? false,
    genres: genresRaw.map((genre, index) => {
      const item = v.plainObject(genre, `media.genres[${index}]`);
      return {
        id: v.requiredInteger(item, 'id', { min: 0 }),
        name: v.requiredString(item, 'name', { maxLength: 100 }),
      };
    }),
  };
}

function optionalVoteAverage(media) {
  const value = media.tmdbVoteAverage;
  if (value === undefined || value === null) return 0;
  if (typeof value !== 'number' || Number.isNaN(value) || value < 0 || value > 10) {
    throw badRequest('Campo non valido: media.tmdbVoteAverage.', {
      field: 'media.tmdbVoteAverage',
      reason: 'deve essere un numero fra 0 e 10',
    });
  }
  return value;
}

module.exports = {
  EVENT_TYPES,
  MEDIA_TYPES,
  STATUSES,
  add,
  addEvent,
  changeStatus,
  getAll,
  getEvents,
  markProgress,
  patch,
  remove,
};
