'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { cacheKey, isAllowedRoute } = require('../src/tmdb/client');

test('la chiave di cache non dipende dall\'ordine dei parametri', () => {
  const first = cacheKey('search/movie', new URLSearchParams('query=dune&page=2'));
  const second = cacheKey('search/movie', new URLSearchParams('page=2&query=dune'));
  assert.equal(first, second);
});

test('la chiave di cache scarta i parametri non consentiti', () => {
  const withNoise = cacheKey(
    'search/movie',
    new URLSearchParams('query=dune&api_key=segreto&debug=1'),
  );
  const withoutNoise = cacheKey('search/movie', new URLSearchParams('query=dune'));
  assert.equal(withNoise, withoutNoise);
  assert.ok(!withNoise.includes('segreto'));
});

test('la lingua ha un default stabile', () => {
  const explicit = cacheKey('search/movie', new URLSearchParams('language=it-IT&query=dune'));
  const implicit = cacheKey('search/movie', new URLSearchParams('query=dune'));
  assert.equal(explicit, implicit);
});

test('le rotte TMDB ammesse sono quelle del proxy', () => {
  const allowed = [
    'search/movie',
    'search/tv',
    'discover/movie',
    'discover/tv',
    'movie/693134',
    'tv/1399',
    'genre/movie/list',
    'genre/tv/list',
    'configuration',
    'person/500/combined_credits',
  ];
  for (const route of allowed) assert.ok(isAllowedRoute(route), route);

  const denied = [
    'search/person',
    'person/500',
    'movie/693134/credits',
    'trending/movie/day',
    '',
  ];
  for (const route of denied) assert.ok(!isAllowedRoute(route), route);
});
