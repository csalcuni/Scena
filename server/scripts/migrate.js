'use strict';

/**
 * Applica le migrazioni SQL in `server/migrations`, in ordine di nome.
 *
 * - Ogni file viene eseguito in una transazione.
 * - I file già applicati sono registrati in `scena.schema_migrations`.
 * - Todo: il file 001 è idempotente, quindi rieseguirlo su un database già
 *   creato (per esempio quello inizializzato a mano dal SQL Editor) non fa
 *   danni: viene solo registrato come applicato.
 *
 * Uso: npm run migrate
 */

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const { close, getPool, withTransaction } = require('../src/db');

const migrationsDirectory = path.join(__dirname, '..', 'migrations');

async function main() {
  const files = fs
    .readdirSync(migrationsDirectory)
    .filter((name) => name.endsWith('.sql'))
    .sort();

  if (files.length === 0) {
    console.log('Nessuna migrazione da applicare.');
    return;
  }

  await getPool().query('create schema if not exists scena');
  await getPool().query(
    `create table if not exists scena.schema_migrations (
       name       text primary key,
       checksum   text not null,
       applied_at timestamptz not null default now()
     )`,
  );

  const applied = new Map(
    (
      await getPool().query('select name, checksum from scena.schema_migrations')
    ).rows.map((row) => [row.name, row.checksum]),
  );

  for (const file of files) {
    const sql = fs.readFileSync(path.join(migrationsDirectory, file), 'utf8');
    const checksum = crypto.createHash('sha256').update(sql).digest('hex');
    const previous = applied.get(file);

    if (previous === checksum) {
      console.log(`= ${file} già applicata`);
      continue;
    }
    if (previous && previous !== checksum) {
      throw new Error(
        `${file} è già stata applicata con un contenuto diverso: aggiungi una ` +
          'nuova migrazione invece di modificare quella esistente.',
      );
    }

    process.stdout.write(`> ${file} … `);
    await withTransaction(async (client) => {
      await client.query(sql);
      await client.query(
        `insert into scena.schema_migrations (name, checksum) values ($1, $2)
         on conflict (name) do update set checksum = excluded.checksum`,
        [file, checksum],
      );
    });
    console.log('ok');
  }

  console.log('Migrazioni completate.');
}

main()
  .catch((error) => {
    console.error('\n[migrate] errore:', error.message);
    process.exitCode = 1;
  })
  .finally(async () => {
    await close();
  });
