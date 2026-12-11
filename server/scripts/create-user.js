'use strict';

/**
 * Crea un utente di Scena (la registrazione è chiusa).
 *
 * Uso:
 *   npm run create-user -- <email> [password]
 *
 * Senza password ne viene generata una e stampata una sola volta. Insieme
 * all'utente vengono create la riga delle preferenze e la lista di default
 * "Da vedere", così il client trova uno stato coerente al primo accesso.
 */

const crypto = require('node:crypto');

const { close, withTransaction } = require('../src/db');
const { assertPassword, hashPassword } = require('../src/auth/passwords');

const DEFAULT_LIST_NAME = 'Da vedere';

async function main() {
  const [rawEmail, rawPassword] = process.argv.slice(2);
  const email = (rawEmail ?? '').trim().toLowerCase();
  const password = rawPassword ?? crypto.randomBytes(18).toString('base64url');
  const generatedPassword = !rawPassword;

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new Error('Email non valida. Uso: npm run create-user -- <email> [password]');
  }
  assertPassword(password);

  const passwordHash = await hashPassword(password);

  const created = await withTransaction(async (client) => {
    const result = await client.query(
      'insert into scena.users (email, password_hash) values ($1, $2) returning id, email',
      [email, passwordHash],
    );
    const user = result.rows[0];

    await client.query(
      'insert into scena.user_preferences (user_id) values ($1) on conflict do nothing',
      [user.id],
    );
    await client.query(
      `insert into scena.library_lists (user_id, name, is_default)
       values ($1, $2, true)
       on conflict do nothing`,
      [user.id, DEFAULT_LIST_NAME],
    );

    return user;
  });

  console.log(`Utente creato: ${created.email}`);
  console.log(`id: ${created.id}`);
  if (generatedPassword) {
    console.log(`password: ${password}`);
    console.log('(annotala: non viene salvata in chiaro da nessuna parte)');
  }
}

main()
  .catch((error) => {
    if (error.code === '23505') {
      console.error('[create-user] errore: esiste già un utente con questa email.');
    } else {
      console.error('[create-user] errore:', error.message);
    }
    process.exitCode = 1;
  })
  .finally(async () => {
    await close();
  });
