'use strict';

// Invio OTP via Resend: verifiche senza database e senza chiamate reali.

const test = require('node:test');
const assert = require('node:assert/strict');

const { config } = require('../src/config');
const mail = require('../src/mail');

function withPatchedEnv({ apiKey, mailFrom, fetchImpl }, fn) {
  const original = {
    apiKey: config.resendApiKey,
    mailFrom: config.mailFrom,
    fetch: globalThis.fetch,
  };
  config.resendApiKey = apiKey;
  config.mailFrom = mailFrom;
  if (fetchImpl) globalThis.fetch = fetchImpl;
  return Promise.resolve()
    .then(fn)
    .finally(() => {
      config.resendApiKey = original.apiKey;
      config.mailFrom = original.mailFrom;
      globalThis.fetch = original.fetch;
    });
}

test('con provider configurato invia il codice via API Resend', async () => {
  const calls = [];
  await withPatchedEnv(
    {
      apiKey: 're_chiave_di_test',
      mailFrom: 'Scena <noreply@scena.mov>',
      fetchImpl: async (url, init) => {
        calls.push({ url, init });
        return new Response(JSON.stringify({ id: 'email_di_test' }), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      },
    },
    async () => {
      await mail.sendOtpEmail({ email: 'utente@example.com', code: '123456' });
    },
  );

  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://api.resend.com/emails');
  assert.equal(calls[0].init.method, 'POST');
  assert.equal(calls[0].init.headers.Authorization, 'Bearer re_chiave_di_test');
  assert.equal(calls[0].init.headers['Content-Type'], 'application/json');

  const payload = JSON.parse(calls[0].init.body);
  assert.equal(payload.from, 'Scena <noreply@scena.mov>');
  assert.deepEqual(payload.to, ['utente@example.com']);
  assert.match(payload.subject, /codice/i);
  assert.match(payload.text, /123456/);
  assert.match(payload.html, /123456/);
  assert.match(payload.html, /letter-spacing/);
});

test('senza configurazione ripiega sul log e non chiama la rete', async () => {
  let fetched = false;
  const logged = [];
  const originalLog = console.log;
  console.log = (...args) => logged.push(args.join(' '));

  try {
    await withPatchedEnv(
      {
        apiKey: '',
        mailFrom: '',
        fetchImpl: async () => {
          fetched = true;
          throw new Error('la rete non va chiamata');
        },
      },
      async () => {
        await mail.sendOtpEmail({ email: 'utente@example.com', code: '654321' });
      },
    );
  } finally {
    console.log = originalLog;
  }

  assert.equal(fetched, false);
  assert.ok(logged.some((line) => line.includes('654321') && line.includes('utente@example.com')));
});

test('un errore di Resend viene propagato con lo stato HTTP', async () => {
  await assert.rejects(
    () =>
      withPatchedEnv(
        {
          apiKey: 're_chiave_di_test',
          mailFrom: 'Scena <noreply@scena.mov>',
          fetchImpl: async () =>
            new Response(JSON.stringify({ message: 'dominio non verificato' }), {
              status: 403,
              headers: { 'Content-Type': 'application/json' },
            }),
        },
        async () => {
          await mail.sendOtpEmail({ email: 'utente@example.com', code: '123456' });
        },
      ),
    /Resend 403/,
  );
});
