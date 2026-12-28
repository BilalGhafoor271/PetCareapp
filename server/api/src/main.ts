// Starts the Petlee API.
import { buildApp } from './app.ts';
import { cleanup } from './auth.ts';
import { config } from './config.ts';
import { pool } from './db.ts';

const app = await buildApp();
const hourly = setInterval(() => cleanup().catch((e) => app.log.error(e, 'cleanup')), 3600_000);

async function stop() {
  clearInterval(hourly);
  await app.close();
  await pool.end();
  process.exit(0);
}
process.on('SIGTERM', stop);
process.on('SIGINT', stop);

await app.listen({ port: config.port, host: config.host });
