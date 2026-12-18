'use strict';

/**
 * Test di integrazione della registrazione con OTP contro un Postgres reale.
 *
 * Si attivano solo con `TEST_DATABASE_URL` impostata, come gli altri test DB:
 *   TEST_DATABASE_URL=postgres://... npm test
 *
 * L'invio email è sostituito da una funzione che cattura il codice: nel
 * database vive solo l'hash.
 */

const databaseUrl = process.env.TEST_DATABASE_URL;
process.env.DATABASE_URL = databaseUrl ?? 'postgres://placeholder/placeholder';

const { after, before, beforeEach, test } = require('node:test');
const assert = require('node:assert/strict');

const { createApp } = require('../src/app');
const { close, query } = require('../src/db');
const { hashPassword } = require('../src/auth/passwords');
const rateLimit = require('../src/auth/rate_limit');
const mail = require('../src/mail');

const skip = databaseUrl ? false : 'TEST_DATABASE_URL non impostata';

const PASSWORD = 'password-di-test-123';
const EMAIL_PREFIX = 'reg.';

let server;
let baseUrl;
let sent;

before(async () => {
  if (skip) return;

  sent = [];
  mail.sendOtpEmail = async ({ email, code }) => {
    sent.push({ email, code });
  };

  await cleanUp();

  const { server: httpServer } = createApp();
  server = httpServer;
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

beforeEach(() => {
  rateLimit.reset();
  if (sent) sent.length = 0;
});

after(async () => {
  if (skip) return;
  await new Promise((resolve) => server.close(resolve));
  await cleanUp();
  await close();
});

async function cleanUp() {
  await query(`delete from scena.users where email like '${EMAIL_PREFIX}%@test.local'`);
  await query(
    `delete from scena.registration_codes where email like '${EMAIL_PREFIX}%@test.local'`,
  );
}

test('registrazione: 202, poi OTP confermato crea utente e sessione', { skip }, async () => {
  const email = 'reg.happy@test.local';

  const registered = await api('POST', '/v1/auth/register', {
    body: { email, password: PASSWORD },
  });
  assert.equal(registered.status, 202);

  const delivered = sent.filter((entry) => entry.email === email);
  assert.equal(delivered.length, 1);
  assert.match(delivered[0].code, /^\d{6}$/);

  const verified = await api('POST', '/v1/auth/verify-registration', {
    body: { email, code: delivered[0].code },
  });
  assert.equal(verified.status, 200);
  assert.ok(verified.body.token);
  assert.equal(verified.body.user.email, email);

  // Login automatico: il token funziona, e anche il login con password.
  const me = await api('GET', '/v1/auth/me', { token: verified.body.token });
  assert.equal(me.status, 200);

  const login = await api('POST', '/v1/auth/login', {
    body: { email, password: PASSWORD },
  });
  assert.equal(login.status, 200);

  const pending = await query(
    'select 1 from scena.registration_codes where email = $1',
    [email],
  );
  assert.equal(pending.rowCount, 0);

  const preferences = await query(
    `select 1 from scena.user_preferences p
       join scena.users u on u.id = p.user_id
      where u.email = $1`,
    [email],
  );
  assert.equal(preferences.rowCount, 1);

  const lists = await query(
    `select name, is_default from scena.library_lists l
       join scena.users u on u.id = l.user_id
      where u.email = $1`,
    [email],
  );
  assert.equal(lists.rowCount, 1);
  assert.equal(lists.rows[0].name, 'Da vedere');
  assert.equal(lists.rows[0].is_default, true);
});

test('codice errato: 400 e tentativi incrementati', { skip }, async () => {
  const email = 'reg.wrong@test.local';
  await api('POST', '/v1/auth/register', { body: { email, password: PASSWORD } });

  const wrong = await api('POST', '/v1/auth/verify-registration', {
    body: { email, code: wrongCodeFor(email) },
  });
  assert.equal(wrong.status, 400);

  const row = await query(
    'select attempts from scena.registration_codes where email = $1',
    [email],
  );
  assert.equal(row.rows[0].attempts, 1);
});

test('dopo 5 tentativi errati: 429', { skip }, async () => {
  const email = 'reg.attempts@test.local';
  await api('POST', '/v1/auth/register', { body: { email, password: PASSWORD } });

  for (let i = 0; i < 5; i += 1) {
    const response = await api('POST', '/v1/auth/verify-registration', {
      body: { email, code: wrongCodeFor(email) },
    });
    assert.equal(response.status, 400);
  }

  const blocked = await api('POST', '/v1/auth/verify-registration', {
    body: { email, code: wrongCodeFor(email) },
  });
  assert.equal(blocked.status, 429);
});

test('codice scaduto: 400 e richiesta cancellata', { skip }, async () => {
  const email = 'reg.expired@test.local';
  await api('POST', '/v1/auth/register', { body: { email, password: PASSWORD } });
  await query(
    `update scena.registration_codes
        set sent_at = now() - interval '11 minutes',
            expires_at = now() - interval '1 minute'
      where email = $1`,
    [email],
  );

  const code = sent.find((entry) => entry.email === email).code;
  const verified = await api('POST', '/v1/auth/verify-registration', {
    body: { email, code },
  });
  assert.equal(verified.status, 400);

  const row = await query(
    'select 1 from scena.registration_codes where email = $1',
    [email],
  );
  assert.equal(row.rowCount, 0);
});

test('email già registrata: 409 esplicito', { skip }, async () => {
  const email = 'reg.duplicate@test.local';
  await query('insert into scena.users (email, password_hash) values ($1, $2)', [
    email,
    await hashPassword(PASSWORD),
  ]);

  const response = await api('POST', '/v1/auth/register', {
    body: { email, password: PASSWORD },
  });
  assert.equal(response.status, 409);
  assert.equal(response.body.code, 'email_already_registered');
});

test('password troppo corta: 400', { skip }, async () => {
  const response = await api('POST', '/v1/auth/register', {
    body: { email: 'reg.short@test.local', password: 'corta' },
  });
  assert.equal(response.status, 400);
});

test('reinvia codice: il vecchio non vale più, il nuovo sì', { skip }, async () => {
  const email = 'reg.resend@test.local';
  await api('POST', '/v1/auth/register', { body: { email, password: PASSWORD } });
  const first = sent.find((entry) => entry.email === email).code;

  const resent = await api('POST', '/v1/auth/resend-code', { body: { email } });
  assert.equal(resent.status, 202);

  const codes = sent.filter((entry) => entry.email === email).map((entry) => entry.code);
  assert.equal(codes.length, 2);
  const second = codes[1];

  if (first !== second) {
    const oldCode = await api('POST', '/v1/auth/verify-registration', {
      body: { email, code: first },
    });
    assert.equal(oldCode.status, 400);
  }

  const verified = await api('POST', '/v1/auth/verify-registration', {
    body: { email, code: second },
  });
  assert.equal(verified.status, 200);
});

test('rate limit per email: la quarta richiesta è 429', { skip }, async () => {
  const email = 'reg.limit@test.local';
  for (let i = 0; i < 3; i += 1) {
    const response = await api('POST', '/v1/auth/register', {
      body: { email, password: PASSWORD },
    });
    assert.equal(response.status, 202);
  }

  const blocked = await api('POST', '/v1/auth/register', {
    body: { email, password: PASSWORD },
  });
  assert.equal(blocked.status, 429);
});

/** Un codice a 6 cifre diverso da quello realmente inviato. */
function wrongCodeFor(email) {
  const real = sent.find((entry) => entry.email === email)?.code;
  return real === '000000' ? '111111' : '000000';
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
