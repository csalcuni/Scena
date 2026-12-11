'use strict';

/**
 * Test di integrazione delle rotte di libreria contro un Postgres reale.
 *
 * Si attivano solo con `TEST_DATABASE_URL` impostata (es. il container di test):
 *   TEST_DATABASE_URL=postgres://... npm test
 * Senza quella variabile i test vengono saltati, così `npm test` resta verde
 * anche su una macchina senza database.
 */

const databaseUrl = process.env.TEST_DATABASE_URL;
process.env.DATABASE_URL = databaseUrl ?? 'postgres://placeholder/placeholder';

const { after, before, test } = require('node:test');
const assert = require('node:assert/strict');

const { createApp } = require('../src/app');
const { close, query } = require('../src/db');
const { hashPassword } = require('../src/auth/passwords');

const skip = databaseUrl ? false : 'TEST_DATABASE_URL non impostata';

let server;
let baseUrl;
let token;
let otherToken;
let movieEntry;
let showEntry;
let customList;

const ALICE = 'alice@test.local';
const BOB = 'bob@test.local';
const PASSWORD = 'password-di-test-123';

const movieMedia = {
  tmdbId: 693134,
  mediaType: 'movie',
  title: 'Dune - Parte due',
  originalTitle: 'Dune: Part Two',
  overview: 'Paul Atreides e i Fremen.',
  releaseDate: '2024-02-27T00:00:00.000',
  runtimeMinutes: 166,
  genres: [{ id: 878, name: 'Fantascienza' }],
  tmdbVoteAverage: 8.1,
  isAdult: false,
};

const showMedia = {
  tmdbId: 1399,
  mediaType: 'tv',
  title: 'Il Trono di Spade',
  numberOfSeasons: 8,
  numberOfEpisodes: 73,
  episodeRuntimeMinutes: 57,
  genres: [{ id: 18, name: 'Dramma' }],
};

before(async () => {
  if (skip) return;

  await query('delete from scena.users where lower(email) in ($1, $2)', [ALICE, BOB]);
  for (const email of [ALICE, BOB]) {
    await query('insert into scena.users (email, password_hash) values ($1, $2)', [
      email,
      await hashPassword(PASSWORD),
    ]);
  }

  const { server: httpServer } = createApp();
  server = httpServer;
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;

  token = await login(ALICE);
  otherToken = await login(BOB);
});

after(async () => {
  if (skip) return;
  await new Promise((resolve) => server.close(resolve));
  await query('delete from scena.users where lower(email) in ($1, $2)', [ALICE, BOB]);
  await close();
});

test('libreria vuota: default list creata al primo accesso', { skip }, async () => {
  const { status, body } = await api('GET', '/v1/library', { token });
  assert.equal(status, 200);
  assert.deepEqual(body.entries, []);
  assert.equal(body.lists.length, 1);
  assert.equal(body.lists[0].name, 'Da vedere');
  assert.equal(body.lists[0].isDefault, true);
});

test('rotte protette: senza token 401', { skip }, async () => {
  assert.equal((await api('GET', '/v1/library')).status, 401);
  assert.equal((await api('GET', '/v1/preferences')).status, 401);
});

test('aggiunta film: 201, releaseDate normalizzata, lista di default', { skip }, async () => {
  const { status, body } = await api('POST', '/v1/library', {
    token,
    body: { media: movieMedia },
  });
  assert.equal(status, 201);
  movieEntry = body.entry;
  assert.equal(movieEntry.status, 'to_watch');
  assert.equal(movieEntry.media.releaseDate, '2024-02-27');
  assert.equal(movieEntry.media.tmdbId, 693134);
  assert.deepEqual(movieEntry.media.genres, [{ id: 878, name: 'Fantascienza' }]);
  assert.equal(movieEntry.listIds.length, 1);
  assert.deepEqual(movieEntry.tags, []);
});

test('doppia aggiunta: 409 con la entry esistente', { skip }, async () => {
  const { status, body } = await api('POST', '/v1/library', {
    token,
    body: { media: movieMedia },
  });
  assert.equal(status, 409);
  assert.equal(body.code, 'already_in_library');
  assert.equal(body.entry.id, movieEntry.id);
});

test('serie in corso: stagione/episodio 1 e evento started', { skip }, async () => {
  const { status, body } = await api('POST', '/v1/library', {
    token,
    body: { media: showMedia, status: 'in_progress' },
  });
  assert.equal(status, 201);
  showEntry = body.entry;
  assert.equal(showEntry.currentSeason, 1);
  assert.equal(showEntry.currentEpisode, 1);

  const events = await api('GET', `/v1/entries/${showEntry.id}/events`, { token });
  assert.equal(events.status, 200);
  assert.equal(events.body.events.length, 1);
  assert.equal(events.body.events[0].eventType, 'started');
});

test('cambio stato: eventi paused -> resumed -> completed', { skip }, async () => {
  const paused = await api('POST', `/v1/entries/${showEntry.id}/status`, {
    token,
    body: { status: 'paused' },
  });
  assert.equal(paused.status, 200);
  assert.equal(paused.body.entry.status, 'paused');

  const resumed = await api('POST', `/v1/entries/${showEntry.id}/status`, {
    token,
    body: { status: 'in_progress' },
  });
  assert.equal(resumed.body.entry.status, 'in_progress');

  const completed = await api('POST', `/v1/entries/${showEntry.id}/status`, {
    token,
    body: { status: 'completed' },
  });
  assert.equal(completed.body.entry.status, 'completed');

  const events = await api('GET', `/v1/entries/${showEntry.id}/events`, { token });
  const types = events.body.events.map((event) => event.eventType);
  assert.deepEqual(types.sort(), ['completed', 'paused', 'resumed', 'started']);
});

test('progresso serie: marca l\'episodio visto e avanza', { skip }, async () => {
  const { status, body } = await api('POST', `/v1/entries/${showEntry.id}/progress`, {
    token,
    body: { season: 1, episode: 3 },
  });
  assert.equal(status, 200);
  assert.equal(body.entry.currentSeason, 1);
  assert.equal(body.entry.currentEpisode, 4);
  assert.equal(body.entry.status, 'in_progress');

  const events = await api('GET', `/v1/entries/${showEntry.id}/events`, { token });
  const watched = events.body.events.find((event) => event.eventType === 'episode_watched');
  assert.equal(watched.season, 1);
  assert.equal(watched.episode, 3);
});

test('progresso su un film: 400', { skip }, async () => {
  const { status, body } = await api('POST', `/v1/entries/${movieEntry.id}/progress`, {
    token,
    body: { season: 1, episode: 1 },
  });
  assert.equal(status, 400);
  assert.equal(body.code, 'validation');
});

test('PATCH: voto, nota, tag', { skip }, async () => {
  const { status, body } = await api('PATCH', `/v1/entries/${movieEntry.id}`, {
    token,
    body: { personalRating: 9, personalNote: 'Bello.', tags: ['noir', '  rewatch ', 'noir'] },
  });
  assert.equal(status, 200);
  assert.equal(body.entry.personalRating, 9);
  assert.equal(body.entry.personalNote, 'Bello.');
  assert.deepEqual(body.entry.tags, ['noir', 'rewatch']);
});

test('PATCH: azzerare voto e nota con null', { skip }, async () => {
  const { body } = await api('PATCH', `/v1/entries/${movieEntry.id}`, {
    token,
    body: { personalRating: null, personalNote: null },
  });
  assert.equal(body.entry.personalRating, null);
  assert.equal(body.entry.personalNote, null);
});

test('PATCH: lo stato è rifiutato di proposito', { skip }, async () => {
  const { status, body } = await api('PATCH', `/v1/entries/${movieEntry.id}`, {
    token,
    body: { status: 'completed' },
  });
  assert.equal(status, 400);
  assert.match(body.error, /\/status/);
});

test('PATCH: voto fuori scala -> 400; entry inesistente -> 404', { skip }, async () => {
  assert.equal(
    (await api('PATCH', `/v1/entries/${movieEntry.id}`, { token, body: { personalRating: 11 } }))
      .status,
    400,
  );
  assert.equal(
    (
      await api('PATCH', '/v1/entries/00000000-0000-4000-8000-000000000000', {
        token,
        body: { personalRating: 5 },
      })
    ).status,
    404,
  );
});

test('liste: creazione, nome duplicato, default non modificabile', { skip }, async () => {
  const created = await api('POST', '/v1/lists', { token, body: { name: 'Noir' } });
  assert.equal(created.status, 201);
  customList = created.body.list;

  const duplicate = await api('POST', '/v1/lists', { token, body: { name: '  noir ' } });
  assert.equal(duplicate.status, 409);
  assert.equal(duplicate.body.code, 'list_name_taken');

  const all = await api('GET', '/v1/lists', { token });
  const defaultList = all.body.lists.find((list) => list.isDefault);
  assert.equal(all.body.lists.length, 2);

  assert.equal(
    (await api('PATCH', `/v1/lists/${defaultList.id}`, { token, body: { name: 'Altro' } })).status,
    400,
  );
  assert.equal((await api('DELETE', `/v1/lists/${defaultList.id}`, { token })).status, 400);
});

test('PATCH listIds: sostituisce le liste della entry', { skip }, async () => {
  const { status, body } = await api('PATCH', `/v1/entries/${movieEntry.id}`, {
    token,
    body: { listIds: [customList.id] },
  });
  assert.equal(status, 200);
  assert.deepEqual(body.entry.listIds, [customList.id]);
});

test('eliminare una lista: la entry torna nella default', { skip }, async () => {
  assert.equal((await api('DELETE', `/v1/lists/${customList.id}`, { token })).status, 204);

  const all = await api('GET', '/v1/library', { token });
  const defaultList = all.body.lists.find((list) => list.isDefault);
  const entry = all.body.entries.find((item) => item.id === movieEntry.id);
  assert.deepEqual(entry.listIds, [defaultList.id]);
});

test('preferenze: GET crea la riga, PUT sostituisce in blocco', { skip }, async () => {
  const initial = await api('GET', '/v1/preferences', { token });
  assert.equal(initial.status, 200);
  assert.equal(initial.body.preferences.preferredRuntimeMinutes, 120);
  assert.equal(initial.body.preferences.onboardingCompleted, false);

  const updated = await api('PUT', '/v1/preferences', {
    token,
    body: {
      streamingServices: ['netflix', 'prime'],
      preferredGenres: [878, 18],
      avoidedGenres: [27],
      preferredRuntimeMinutes: 100,
      hardExclusions: { keywords: ['western'], genreIds: [10749], mediaTypes: ['tv'] },
      themeMode: 'dark',
      onboardingCompleted: true,
    },
  });
  assert.equal(updated.status, 200);
  assert.equal(updated.body.preferences.preferredRuntimeMinutes, 100);
  assert.deepEqual(updated.body.preferences.hardExclusions.mediaTypes, ['tv']);

  const reread = await api('GET', '/v1/preferences', { token });
  assert.deepEqual(reread.body.preferences, updated.body.preferences);
});

test('preferenze: tema non valido -> 400', { skip }, async () => {
  const { status } = await api('PUT', '/v1/preferences', {
    token,
    body: { themeMode: 'fluo' },
  });
  assert.equal(status, 400);
});

test('scarti: idempotenti, poi svuotati', { skip }, async () => {
  const first = await api('POST', '/v1/suggestions/dismissed', {
    token,
    body: { tmdbId: 603, mediaType: 'movie', reason: 'visto' },
  });
  assert.equal(first.status, 201);

  await api('POST', '/v1/suggestions/dismissed', {
    token,
    body: { tmdbId: 603, mediaType: 'movie', reason: 'non mi va' },
  });
  const all = await api('GET', '/v1/suggestions/dismissed', { token });
  assert.equal(all.body.suggestions.length, 1);
  assert.equal(all.body.suggestions[0].reason, 'non mi va');

  assert.equal((await api('DELETE', '/v1/suggestions/dismissed', { token })).status, 204);
  assert.equal((await api('GET', '/v1/suggestions/dismissed', { token })).body.suggestions.length, 0);
});

test('isolamento fra utenti: le entry di Alice non esistono per Bob', { skip }, async () => {
  assert.equal(
    (await api('PATCH', `/v1/entries/${movieEntry.id}`, { token: otherToken, body: { personalRating: 1 } }))
      .status,
    404,
  );
  assert.equal(
    (await api('DELETE', `/v1/entries/${movieEntry.id}`, { token: otherToken })).status,
    404,
  );
  assert.equal((await api('GET', '/v1/library', { token: otherToken })).body.entries.length, 0);
});

test('eliminazione entry: 204, poi 404 sugli eventi', { skip }, async () => {
  assert.equal((await api('DELETE', `/v1/entries/${movieEntry.id}`, { token })).status, 204);
  assert.equal((await api('DELETE', `/v1/entries/${movieEntry.id}`, { token })).status, 404);
  assert.equal((await api('GET', `/v1/entries/${showEntry.id}/events`, { token })).status, 200);
});

// --- helper ---------------------------------------------------------------

async function login(email) {
  const { status, body } = await api('POST', '/v1/auth/login', {
    body: { email, password: PASSWORD },
  });
  assert.equal(status, 200, `login fallito per ${email}`);
  return body.token;
}

async function api(method, path, { token: bearer, body } = {}) {
  const headers = {};
  if (bearer) headers.Authorization = `Bearer ${bearer}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';

  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });

  const text = await response.text();
  return {
    status: response.status,
    headers: response.headers,
    body: text ? JSON.parse(text) : null,
  };
}
