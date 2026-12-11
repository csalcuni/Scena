'use strict';

/**
 * Preferenze: una riga per utente. Prima era la riga `id = 1` di Drift.
 * `PUT` sostituisce tutto, come `UserPreferences.fromJson`.
 */

const { one, query } = require('../db');
const { preferencesJson } = require('../mappers');

async function get(userId) {
  await query(
    'insert into scena.user_preferences (user_id) values ($1) on conflict do nothing',
    [userId],
  );
  const row = await one('select * from scena.user_preferences where user_id = $1', [userId]);
  return preferencesJson(row);
}

async function replace(userId, preferences) {
  const row = await one(
    `insert into scena.user_preferences
       (user_id, streaming_services, preferred_genres, avoided_genres,
        preferred_runtime_minutes, hard_exclusions, theme_mode, onboarding_completed)
     values ($1, $2, $3, $4, $5, $6, $7, $8)
     on conflict (user_id) do update set
       streaming_services = excluded.streaming_services,
       preferred_genres = excluded.preferred_genres,
       avoided_genres = excluded.avoided_genres,
       preferred_runtime_minutes = excluded.preferred_runtime_minutes,
       hard_exclusions = excluded.hard_exclusions,
       theme_mode = excluded.theme_mode,
       onboarding_completed = excluded.onboarding_completed
     returning *`,
    [
      userId,
      JSON.stringify(preferences.streamingServices),
      JSON.stringify(preferences.preferredGenres),
      JSON.stringify(preferences.avoidedGenres),
      preferences.preferredRuntimeMinutes,
      JSON.stringify(preferences.hardExclusions),
      preferences.themeMode,
      preferences.onboardingCompleted,
    ],
  );
  return preferencesJson(row);
}

module.exports = { get, replace };
