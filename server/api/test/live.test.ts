import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import type { FastifyInstance } from 'fastify';
import { call, signUp, start, stop, type Session } from './helpers.ts';

let app: FastifyInstance;
let url = '';
before(async () => {
  app = await start({ live: true });
  await app.listen({ port: 0, host: '127.0.0.1' });
  const addr = app.server.address();
  url = `ws://127.0.0.1:${typeof addr === 'object' && addr ? addr.port : 0}/live`;
});
after(stop);

type Live = { ws: WebSocket; got: Record<string, unknown>[] };

async function connect(s: Session): Promise<Live> {
  const ws = new WebSocket(url);
  const got: Record<string, unknown>[] = [];
  ws.onmessage = (e) => got.push(JSON.parse(String(e.data)));
  await new Promise((ok, fail) => {
    ws.onopen = ok;
    ws.onerror = fail;
  });
  ws.send(JSON.stringify({ type: 'auth', token: s.access_token }));
  await until(() => got.some((m) => m.type === 'ready'));
  return { ws, got };
}

async function until(ok: () => boolean, ms = 3000) {
  const end = Date.now() + ms;
  while (!ok()) {
    if (Date.now() > end) throw new Error('timed out');
    await new Promise((r) => setTimeout(r, 25));
  }
}

test('a new chat message reaches the chat members live, and nobody else', async () => {
  const a = await signUp(app, 'Sara');
  const b = await signUp(app, 'Ali');
  const c = await signUp(app, 'Stranger');
  const chat = (await call(app, a, 'POST', '/rpc/start_dm', { p_user: b.user.id })).json();
  assert.match(chat, /^[0-9a-f-]{36}$/);
  const [la, lb, lc] = await Promise.all([connect(a), connect(b), connect(c)]);

  const sent = await call(app, a, 'POST', '/db/insert', { table: 'messages', rows: { chat_id: chat, user_id: a.user.id, body: 'Hi Ali' }, single: 'one' });
  assert.equal(sent.statusCode, 201, sent.body);
  const change = (l: Live) => l.got.find((m) => m.type === 'change') as { event: string; record: { body: string; chat_id: string } } | undefined;
  await until(() => !!change(lb) && !!change(la));
  assert.equal(change(lb)!.event, 'INSERT');
  assert.equal(change(lb)!.record.body, 'Hi Ali');
  assert.equal(change(lb)!.record.chat_id, chat);
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(change(lc), undefined, 'a stranger gets nothing');

  // a deleted message arrives as an update (soft delete)
  await call(app, a, 'POST', '/rpc/delete_message', { p_id: sent.json().id });
  await until(() => lb.got.some((m) => m.type === 'change' && m.event === 'UPDATE'));
  for (const l of [la, lb, lc]) l.ws.close();
});

test('a bad token is refused on the live connection', async () => {
  const ws = new WebSocket(url);
  const got: Record<string, unknown>[] = [];
  ws.onmessage = (e) => got.push(JSON.parse(String(e.data)));
  await new Promise((ok) => (ws.onopen = ok));
  ws.send(JSON.stringify({ type: 'auth', token: 'not-a-token' }));
  await until(() => got.length > 0);
  assert.equal(got[0].type, 'error');
  ws.close();
});
