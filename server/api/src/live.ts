// Live chat over a WebSocket at /live.
//
// The app connects, then sends {"type":"auth","token":"<access token>"} (again after each refresh).
// When a message is added or changed, Postgres announces it (pg_notify, see db/01_api.sql). The
// server then reads that message as each connected person; Row Level Security returns it only to
// members of that chat, and only they get:
//   {"type":"change","table":"messages","event":"INSERT"|"UPDATE","record":{...}}
import pg from 'pg';
import type { WebSocket } from 'ws';
import type { FastifyInstance } from 'fastify';
import { whoFrom } from './auth.ts';
import { config } from './config.ts';
import { asUser, type Who } from './db.ts';

type Client = { socket: WebSocket; who: Who; alive: boolean };
const clients = new Set<Client>();

const send = (c: Client, o: unknown) => {
  if (c.socket.readyState === c.socket.OPEN) c.socket.send(JSON.stringify(o));
};

async function deliver(payload: string) {
  let note: { op: string; id: string };
  try {
    note = JSON.parse(payload);
  } catch {
    return;
  }
  const now = Date.now() / 1000;
  const byUser = new Map<string, Client[]>();
  for (const c of clients) {
    if (!c.who || (c.who.exp && c.who.exp < now)) continue; // signed out or token expired: re-auth first
    const list = byUser.get(c.who.id) ?? [];
    list.push(c);
    byUser.set(c.who.id, list);
  }
  await Promise.all(
    [...byUser.values()].map(async (list) => {
      try {
        const json = await asUser(list[0].who, async (db) =>
          (await db.query(`select to_json(m) j from public.messages m where m.id = $1`, [note.id])).rows[0]?.j as string | undefined,
        );
        if (!json) return;
        const msg = `{"type":"change","table":"messages","event":${JSON.stringify(note.op)},"record":${json}}`;
        for (const c of list) if (c.socket.readyState === c.socket.OPEN) c.socket.send(msg);
      } catch (e) {
        console.error('live: deliver failed:', (e as Error).message);
      }
    }),
  );
}

// one connection that only listens; reconnects if it drops
let listener: pg.Client | null = null;
async function listen() {
  const c = new pg.Client({ connectionString: config.databaseUrl });
  c.on('notification', (n) => {
    if (n.channel === 'petlee_messages' && n.payload) void deliver(n.payload);
  });
  const retry = () => {
    if (listener !== c) return;
    listener = null;
    c.end().catch(() => {});
    setTimeout(() => void listen(), 3000);
  };
  c.on('error', (e) => {
    console.error('live: listener error:', e.message);
    retry();
  });
  c.on('end', retry);
  try {
    listener = c;
    await c.connect();
    await c.query('listen petlee_messages');
  } catch (e) {
    console.error('live: could not listen:', (e as Error).message);
    retry();
  }
}

export async function stopLive() {
  const c = listener;
  listener = null;
  await c?.end().catch(() => {});
  for (const cl of clients) cl.socket.terminate();
  clients.clear();
}

export async function liveRoutes(app: FastifyInstance) {
  await listen();
  const ping = setInterval(() => {
    for (const c of clients) {
      if (!c.alive) {
        c.socket.terminate();
        continue;
      }
      c.alive = false;
      c.socket.ping();
    }
  }, 30_000);
  app.addHook('onClose', async () => {
    clearInterval(ping);
    await stopLive();
  });

  app.get('/live', { websocket: true }, (socket: WebSocket) => {
    const c: Client = { socket, who: null, alive: true };
    clients.add(c);
    socket.on('pong', () => (c.alive = true));
    socket.on('close', () => clients.delete(c));
    socket.on('message', async (raw) => {
      let m: { type?: string; token?: string };
      try {
        m = JSON.parse(String(raw));
      } catch {
        return;
      }
      if (m.type === 'auth' && typeof m.token === 'string') {
        try {
          c.who = await whoFrom('Bearer ' + m.token);
          send(c, { type: 'ready' });
        } catch (e) {
          c.who = null;
          send(c, { type: 'error', code: (e as { code?: string }).code ?? 'bad_jwt' });
        }
      }
    });
  });
}
