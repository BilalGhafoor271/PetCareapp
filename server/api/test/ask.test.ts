// Ask Petlee with OpenRouter faked (no real AI calls, no cost).
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import type { FastifyInstance } from 'fastify';
import { call, signUp, sql, start, stop } from './helpers.ts';

let app: FastifyInstance;
const realFetch = globalThis.fetch;
const asked: { model: string; system: string }[] = [];

function sse(text: string): Response {
  const lines = [...text.match(/.{1,12}/gs)!].map((t) => `data: ${JSON.stringify({ choices: [{ delta: { content: t } }] })}\n\n`);
  lines.push(`data: ${JSON.stringify({ choices: [{ delta: {} }], usage: { prompt_tokens: 900, completion_tokens: 80 } })}\n\ndata: [DONE]\n\n`);
  return new Response(new Blob(lines).stream(), { status: 200, headers: { 'content-type': 'text/event-stream' } });
}

let glmBusy = false;
before(async () => {
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const u = String(input instanceof Request ? input.url : input);
    if (!u.startsWith('https://openrouter.ai/')) return realFetch(input, init);
    const body = JSON.parse(String(init?.body));
    asked.push({ model: body.model, system: body.messages[0].content });
    if (glmBusy && body.model.startsWith('z-ai/')) return new Response('busy', { status: 503 });
    return sse('**Likely:** A mild upset tummy.\n**Do now:**\n1. Small sips of water.<meta>{"urgency":"monitor","chips":["Can he eat rice?"],"actions":[],"remember":[]}</meta>');
  }) as typeof fetch;
  app = await start({ live: false });
});
after(async () => {
  globalThis.fetch = realFetch;
  await stop();
});

const lines = (body: string) => body.trim().split('\n').map((l) => JSON.parse(l));
const ask = { record: 'Milo, beagle, 14 kg. Allergic to chicken.', messages: [{ role: 'user', content: 'He threw up once' }] };

test('streams the answer, the meta line and messages left; uses the daily quota', async () => {
  const s = await signUp(app);
  const r = await call(app, s, 'POST', '/ai/ask-petlee', ask);
  assert.equal(r.statusCode, 200);
  assert.match(String(r.headers['content-type']), /ndjson/);
  const out = lines(r.body);
  const text = out.filter((o) => o.t).map((o) => o.t).join('');
  assert.equal(text, '**Likely:** A mild upset tummy.\n**Do now:**\n1. Small sips of water.');
  assert.ok(!text.includes('<meta>'), 'the meta line is never shown as text');
  assert.deepEqual(out.find((o) => o.meta).meta.chips, ['Can he eat rice?']);
  assert.deepEqual(out.at(-1), { done: true, left: 29 });
  assert.equal(asked.at(-1)!.model, 'z-ai/glm-5.3-flash');
  assert.match(asked.at(-1)!.system, /PET RECORD\nMilo, beagle, 14 kg/);
  assert.equal(sql(`select count(*) from public.ai_usage where user_id = '${s.user.id}'`) !== '0', true);
});

test('falls back to DeepSeek when GLM is busy', async () => {
  const s = await signUp(app);
  glmBusy = true;
  try {
    const out = lines((await call(app, s, 'POST', '/ai/ask-petlee', ask)).body);
    assert.deepEqual(out.at(-1), { done: true, left: 29 });
    assert.equal(asked.at(-1)!.model, 'deepseek/deepseek-v4.1-flash-1214');
  } finally {
    glmBusy = false;
  }
});

test('signed out is refused; a bad request is refused; over the daily limit says so', async () => {
  assert.equal((await call(app, null, 'POST', '/ai/ask-petlee', ask)).statusCode, 401);
  const s = await signUp(app);
  assert.equal((await call(app, s, 'POST', '/ai/ask-petlee', { record: 'x', messages: [] })).statusCode, 400);
  for (let i = 0; i < 30; i++) await call(app, s, 'POST', '/ai/ask-petlee', ask);
  const over = await call(app, s, 'POST', '/ai/ask-petlee', ask);
  assert.equal(over.statusCode, 429);
  assert.equal(over.json().error.code, 'limit');
});
