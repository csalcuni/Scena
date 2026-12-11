'use strict';

// Verifiche lato server che non richiedono un database.

const test = require('node:test');
const assert = require('node:assert/strict');

const { hashPassword, verifyPassword, MIN_PASSWORD_LENGTH } = require('../src/auth/passwords');

test('hash e verifica di una password valida', async () => {
  const stored = await hashPassword('una-password-lunga');
  assert.match(stored, /^scrypt\$\d+\$\d+\$\d+\$[\w-]+\$[\w-]+$/);
  assert.equal(await verifyPassword('una-password-lunga', stored), true);
  assert.equal(await verifyPassword('una-password-lungA', stored), false);
});

test('due hash della stessa password sono diversi (salt casuale)', async () => {
  const first = await hashPassword('stessa-password');
  const second = await hashPassword('stessa-password');
  assert.notEqual(first, second);
  assert.equal(await verifyPassword('stessa-password', first), true);
  assert.equal(await verifyPassword('stessa-password', second), true);
});

test('un record malformato non autentica', async () => {
  for (const stored of ['', 'scrypt', 'bcrypt$1$2$3$4$5', 'scrypt$1$2$3$nonbase64$xx']) {
    assert.equal(await verifyPassword('qualunque', stored), false);
  }
  assert.equal(await verifyPassword('qualunque', undefined), false);
});

test('le password troppo corte sono rifiutate', async () => {
  await assert.rejects(() => hashPassword('corta'), /almeno/);
  await assert.rejects(
    () => hashPassword('a'.repeat(MIN_PASSWORD_LENGTH - 1)),
    /almeno/,
  );
});
