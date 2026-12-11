'use strict';

/** Preferenze dell'utente: una riga, sostituita in blocco dal `PUT`. */

const { currentUser } = require('../auth/current');
const { badRequest } = require('../errors');
const { readJson, sendJson } = require('../http/respond');
const v = require('../http/validate');
const preferences = require('../repositories/preferences');

const THEME_MODES = ['system', 'light', 'dark'];
const MEDIA_TYPES = ['movie', 'tv'];

async function get({ request, response }) {
  const user = await currentUser(request);
  sendJson(response, 200, { preferences: await preferences.get(user.id) });
}

async function replace({ request, response }) {
  const user = await currentUser(request);
  const body = await readJson(request);

  const hardExclusionsRaw = v.has(body, 'hardExclusions')
    ? v.plainObject(body.hardExclusions, 'hardExclusions')
    : {};

  const payload = {
    streamingServices: v.has(body, 'streamingServices')
      ? v.stringArray(body.streamingServices, 'streamingServices', { maxItems: 40 })
      : [],
    preferredGenres: v.has(body, 'preferredGenres')
      ? v.integerArray(body.preferredGenres, 'preferredGenres')
      : [],
    avoidedGenres: v.has(body, 'avoidedGenres')
      ? v.integerArray(body.avoidedGenres, 'avoidedGenres')
      : [],
    preferredRuntimeMinutes:
      v.optionalInteger(body, 'preferredRuntimeMinutes', { min: 1, max: 600 }) ?? 120,
    hardExclusions: {
      keywords: v.has(hardExclusionsRaw, 'keywords')
        ? v.stringArray(hardExclusionsRaw.keywords, 'hardExclusions.keywords')
        : [],
      genreIds: v.has(hardExclusionsRaw, 'genreIds')
        ? v.integerArray(hardExclusionsRaw.genreIds, 'hardExclusions.genreIds')
        : [],
      mediaTypes: v.has(hardExclusionsRaw, 'mediaTypes')
        ? uniqueMediaTypes(hardExclusionsRaw.mediaTypes)
        : [],
    },
    themeMode: v.has(body, 'themeMode')
      ? v.oneOf(body.themeMode, THEME_MODES, 'themeMode')
      : 'system',
    onboardingCompleted: v.optionalBoolean(body, 'onboardingCompleted') ?? false,
  };

  sendJson(response, 200, { preferences: await preferences.replace(user.id, payload) });
}

function uniqueMediaTypes(value) {
  if (!Array.isArray(value)) {
    throw badRequest('Campo non valido: hardExclusions.mediaTypes.', {
      field: 'hardExclusions.mediaTypes',
      reason: 'deve essere una lista',
    });
  }
  for (const entry of value) v.oneOf(entry, MEDIA_TYPES, 'hardExclusions.mediaTypes');
  return [...new Set(value)];
}

module.exports = { get, replace };
