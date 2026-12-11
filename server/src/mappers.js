'use strict';

/**
 * Righe Postgres -> JSON per i client.
 *
 * Regole: nomi in camelCase come le entità Dart, id come stringhe, date
 * ISO-8601 UTC, `jsonb` come JSON vero (non più stringhe come in Drift).
 */

function toIso(value) {
  if (value instanceof Date) return value.toISOString();
  return value ?? null;
}

function mediaJson(row, prefix = '') {
  const get = (name) => row[`${prefix}${name}`];

  return {
    id: get('id'),
    tmdbId: get('tmdb_id'),
    mediaType: get('media_type'),
    title: get('title'),
    originalTitle: get('original_title'),
    posterPath: get('poster_path'),
    backdropPath: get('backdrop_path'),
    overview: get('overview') ?? '',
    releaseDate: get('release_date'),
    runtimeMinutes: get('runtime_minutes'),
    genres: get('genres') ?? [],
    tmdbVoteAverage: get('tmdb_vote_average') ?? 0,
    numberOfSeasons: get('number_of_seasons'),
    numberOfEpisodes: get('number_of_episodes'),
    episodeRuntimeMinutes: get('episode_runtime_minutes'),
    tvStatus: get('tv_status'),
    isAdult: get('is_adult') ?? false,
    createdAt: toIso(get('created_at')),
    updatedAt: toIso(get('updated_at')),
  };
}

function entryJson(row) {
  return {
    id: row.entry_id,
    status: row.status,
    personalRating: row.personal_rating,
    personalNote: row.personal_note,
    tags: row.tags ?? [],
    currentSeason: row.current_season,
    currentEpisode: row.current_episode,
    lastActivityAt: toIso(row.last_activity_at),
    createdAt: toIso(row.entry_created_at),
    updatedAt: toIso(row.entry_updated_at),
    listIds: row.list_ids ?? [],
    media: mediaJson(row, 'media_'),
  };
}

function listJson(row) {
  return {
    id: row.id,
    name: row.name,
    isDefault: row.is_default,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

function eventJson(row) {
  return {
    id: row.id,
    libraryEntryId: row.library_entry_id,
    eventType: row.event_type,
    season: row.season,
    episode: row.episode,
    occurredAt: toIso(row.occurred_at),
    note: row.note,
  };
}

function preferencesJson(row) {
  return {
    streamingServices: row.streaming_services ?? [],
    preferredGenres: row.preferred_genres ?? [],
    avoidedGenres: row.avoided_genres ?? [],
    preferredRuntimeMinutes: row.preferred_runtime_minutes ?? 120,
    hardExclusions: row.hard_exclusions ?? { keywords: [], genreIds: [], mediaTypes: [] },
    themeMode: row.theme_mode ?? 'system',
    onboardingCompleted: row.onboarding_completed ?? false,
    updatedAt: toIso(row.updated_at),
  };
}

function dismissedJson(row) {
  return {
    id: row.id,
    tmdbId: row.tmdb_id,
    mediaType: row.media_type,
    reason: row.reason,
    dismissedAt: toIso(row.dismissed_at),
  };
}

module.exports = {
  mediaJson,
  entryJson,
  listJson,
  eventJson,
  preferencesJson,
  dismissedJson,
};
