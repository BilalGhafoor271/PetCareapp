// Ask Petlee:  POST /ai/ask-petlee  { record, messages }  (signed in)
// Same behaviour as the Supabase Edge Function it replaces: takes one message from the person's daily
// quota (ai_take), asks the model (GLM, DeepSeek fallback, through OpenRouter) and streams the answer
// back as one JSON object per line:
//   {"t": "...text..."}  {"meta": {...}}  {"done": true, "left": 29}  or  {"error": "limit"|"busy"|"failed"}
import type { FastifyInstance } from 'fastify';
import { needUser } from './auth.ts';
import { Busy, clean, DAILY_LIMIT, MAX_TOKENS, MODELS, RULES, viaOpenRouter, type Done } from './ask_core.ts';
import { config } from './config.ts';
import { asUser } from './db.ts';
import { ApiError, bad } from './errors.ts';

export function askRoutes(app: FastifyInstance) {
  app.post('/ai/ask-petlee', async (req, reply) => {
    const who = needUser(req);
    const input = clean(req.body);
    if (!input) throw bad('Bad request.', 'failed');

    const left = await asUser(who, async (c) => (await c.query(`select public.ai_take(p_limit => $1) n`, [DAILY_LIMIT])).rows[0].n as number);
    if (left === -1) throw new ApiError(429, 'limit', 'No messages left today.');

    reply.hijack();
    const res = reply.raw;
    res.writeHead(200, { 'content-type': 'application/x-ndjson; charset=utf-8', 'cache-control': 'no-store', 'x-accel-buffering': 'no' });
    const send = (o: unknown) => res.write(JSON.stringify(o) + '\n');

    let full = '', shown = 0, ok = false, usageIn = 0, usageOut = 0;
    // pass the answer on as it comes, but never the <meta> line (hold back a possible partial tag)
    const onText = (piece: string) => {
      full += piece;
      const cut = full.indexOf('<meta>');
      const end = cut >= 0 ? cut : Math.max(shown, full.length - 6);
      if (end > shown) {
        send({ t: full.slice(shown, end) });
        shown = end;
      }
    };
    try {
      if (!config.openrouterKey) throw new Error('no OPENROUTER_API_KEY');
      // first model that answers wins; move on only while nothing has been written yet
      let r: Done | null = null, lastError: unknown = null;
      for (const model of MODELS) {
        try {
          r = await viaOpenRouter(model, RULES, MAX_TOKENS, input.record, input.turns, onText);
          if (full.trim()) break;
          console.error('ask-petlee empty answer:', model.id);
        } catch (e) {
          lastError = e;
          if (full) throw e; // part of an answer was already sent: don't mix in another model
          console.error('ask-petlee falling back from', model.id, String(e));
        }
      }
      if (!r) throw lastError ?? new Error('no model answered');
      usageIn = r.usageIn;
      usageOut = r.usageOut;
      if (r.refused) {
        send({ t: (shown ? '\n\n' : '') + "I can't help with that one. Ask me anything about your pet's care." });
      } else {
        const cut = full.indexOf('<meta>');
        const rest = full.slice(shown, cut >= 0 ? cut : full.length);
        if (rest) send({ t: rest });
        if (cut >= 0) {
          try {
            send({ meta: JSON.parse(full.slice(cut + 6).split('</meta>')[0]) });
          } catch {
            // a broken meta line only loses the buttons, not the answer
          }
        }
      }
      ok = !!full.trim();
      send(ok ? { done: true, left } : { error: 'failed' });
    } catch (e) {
      if (!(e instanceof Busy)) console.error('ask-petlee:', String(e));
      send({ error: e instanceof Busy ? 'busy' : 'failed' });
    } finally {
      // a failed call gives the message back; record the tokens either way
      await asUser(who, (c) => c.query(`select public.ai_done(p_ok => $1, p_in => $2, p_out => $3)`, [ok, usageIn, usageOut])).catch((e) =>
        console.error('ask-petlee ai_done:', (e as Error).message),
      );
      res.end();
    }
  });
}
