'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { createRouter } = require('../src/http/router');
const { AppError } = require('../src/errors');

function routerForTests() {
  return createRouter()
    .add('GET', '/v1/health', () => 'health')
    .add('GET', '/v1/library/:id', ({ params }) => params)
    .add('GET', '/v1/tmdb/*rest', ({ params }) => params);
}

test('matcha un percorso statico', () => {
  const match = routerForTests().match('GET', '/v1/health');
  assert.equal(match.handler(), 'health');
});

test('estrae i parametri di percorso', () => {
  const match = routerForTests().match('GET', '/v1/library/abc-123');
  assert.deepEqual(match.params, { id: 'abc-123' });
});

test('la coda *rest cattura il resto del percorso', () => {
  const match = routerForTests().match('GET', '/v1/tmdb/search/movie');
  assert.deepEqual(match.params, { rest: 'search/movie' });
});

test('ignora la query string e le barre finali', () => {
  const router = routerForTests();
  assert.ok(router.match('GET', '/v1/health/'));
  assert.equal(router.match('GET', '/v1/health?x=1').handler(), 'health');
});

test('percorso sconosciuto -> null', () => {
  assert.equal(routerForTests().match('GET', '/v1/nope'), null);
});

test('metodo sbagliato -> 405 con i metodi ammessi', () => {
  assert.throws(
    () => routerForTests().match('POST', '/v1/health'),
    (error) => {
      assert.ok(error instanceof AppError);
      assert.equal(error.status, 405);
      assert.deepEqual(error.details.allowed, ['GET']);
      return true;
    },
  );
});
