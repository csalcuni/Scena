'use strict';

/** Suggerimenti scartati: elenco, scarto idempotente, svuotamento. */

const { currentUser } = require('../auth/current');
const { readJson, sendJson, sendNoContent } = require('../http/respond');
const v = require('../http/validate');
const dismissed = require('../repositories/dismissed');

const MEDIA_TYPES = ['movie', 'tv'];

async function getAll({ request, response }) {
  const user = await currentUser(request);
  sendJson(response, 200, { suggestions: await dismissed.all(user.id) });
}

async function dismiss({ request, response }) {
  const user = await currentUser(request);
  const body = await readJson(request);

  const suggestion = await dismissed.dismiss(user.id, {
    tmdbId: v.requiredInteger(body, 'tmdbId', { min: 1 }),
    mediaType: v.oneOf(body.mediaType, MEDIA_TYPES, 'mediaType'),
    reason: v.requiredString(body, 'reason', { maxLength: 100 }),
  });

  sendJson(response, 201, { suggestion });
}

async function clear({ request, response }) {
  const user = await currentUser(request);
  const removed = await dismissed.clear(user.id);
  sendNoContent(response, { 'X-Removed-Count': String(removed) });
}

module.exports = { clear, dismiss, getAll };
