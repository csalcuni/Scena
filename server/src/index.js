'use strict';

/**
 * Avvio del backend di Scena.
 *
 * Si connette a Postgres (Supabase), verifica il DB e mette in ascolto il
 * server su `SCENA_API_HOST:SCENA_API_PORT` (default 0.0.0.0:8788, così anche
 * il telefono sulla LAN lo raggiunge). Configurazione: `.env` alla radice.
 */

const { config, requireDatabaseUrl, hasTmdbCredentials } = require('./config');
const { createApp } = require('./app');
const { close, ping } = require('./db');

async function main() {
  requireDatabaseUrl();
  await ping();

  const { server } = createApp();

  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(config.port, config.host, resolve);
  });

  console.log(`Scena backend in ascolto su http://${config.host}:${config.port}`);
  console.log(
    `TMDB: ${hasTmdbCredentials() ? 'configurato' : 'NON configurato'} · ` +
      `CORS: ${config.allowedOrigins.join(', ')}`,
  );
  console.log(
    `Client: --dart-define=SCENA_API_BASE_URL=http://<ip-di-questa-macchina>:${config.port}`,
  );

  const shutdown = async (signal) => {
    console.log(`\n[server] ${signal}: chiusura in corso…`);
    await new Promise((resolve) => server.close(resolve));
    await close();
    process.exit(0);
  };

  process.on('SIGINT', () => {
    shutdown('SIGINT').catch(() => process.exit(1));
  });
  process.on('SIGTERM', () => {
    shutdown('SIGTERM').catch(() => process.exit(1));
  });
}

main().catch((error) => {
  console.error('[server] avvio fallito:', error.message);
  process.exit(1);
});
