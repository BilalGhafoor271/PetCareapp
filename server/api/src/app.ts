// The Petlee API: one Fastify app with every route. main.ts starts it; tests use it directly.
import Fastify, { type FastifyInstance } from 'fastify';
import websocket from '@fastify/websocket';
import { askRoutes } from './ask.ts';
import { authRoutes, whoFrom } from './auth.ts';
import { loadCatalog } from './catalog.ts';
import { pool } from './db.ts';
import { onError } from './errors.ts';
import { liveRoutes } from './live.ts';
import { resetRoutes } from './reset.ts';
import { restRoutes } from './rest.ts';
import { rpcRoutes } from './rpc.ts';
import { storageRoutes } from './storage.ts';

export async function buildApp(opts: { logger?: boolean; live?: boolean } = {}): Promise<FastifyInstance> {
  await loadCatalog();
  const app = Fastify({
    logger: opts.logger ?? true,
    trustProxy: true, // behind Caddy: the real address comes from X-Forwarded-For
    bodyLimit: 8 * 1024 * 1024, // synced stores can be a few MB
  });
  app.setErrorHandler(onError);
  app.decorateRequest('who', null);

  // who is asking: a token on /auth/* routes is only read where a route needs it
  app.addHook('onRequest', async (req) => {
    const path = req.url.split('?')[0];
    if (path === '/auth/user' || path === '/auth/password' || !path.startsWith('/auth/')) {
      req.who = await whoFrom(req.headers.authorization);
    }
  });

  // someone opening the bare address in a browser
  app.get('/', async () => ({ name: 'Petlee server', status: 'running' }));
  app.setNotFoundHandler((_req, reply) => reply.status(404).send({ error: { code: 'not_found', message: 'Not found.' } }));

  app.get('/health', async () => {
    await pool.query('select 1');
    return { ok: true };
  });

  authRoutes(app);
  resetRoutes(app);
  restRoutes(app);
  rpcRoutes(app);
  storageRoutes(app);
  askRoutes(app);
  if (opts.live !== false) {
    await app.register(websocket, { options: { maxPayload: 64 * 1024 } });
    await app.register(liveRoutes);
  }
  // the database's tables and functions are read again every 5 minutes (after a migration)
  const t = setInterval(() => loadCatalog().catch((e) => app.log.error(e, 'catalog reload')), 5 * 60_000);
  app.addHook('onClose', async () => clearInterval(t));
  return app;
}
