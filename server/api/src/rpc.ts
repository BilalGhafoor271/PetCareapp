// Calling database functions, as the signed-in person:  POST /rpc/<name>  { "p_arg": value, ... }
// Only public functions not starting with "_" (helpers stay internal). Postgres's own EXECUTE
// grants decide who may call each one (several are revoked from signed-out users).
// Results: a function returning rows gives a JSON array, any other gives its value (null for void).
import type { FastifyInstance } from 'fastify';
import { catalog } from './catalog.ts';
import { asUser, ident } from './db.ts';
import { bad } from './errors.ts';

export function rpcRoutes(app: FastifyInstance) {
  app.post('/rpc/:fn', async (req, reply) => {
    const fn = catalog.funcs.get((req.params as { fn: string }).fn);
    if (!fn) throw bad('Unknown function.');
    const body = (req.body ?? {}) as Record<string, unknown>;
    if (typeof body !== 'object' || Array.isArray(body)) throw bad('Send the arguments as an object.');
    const given = Object.keys(body);
    for (const k of given) if (!fn.args.some((a) => a.name === k)) throw bad(`Unknown argument ${k.slice(0, 40)}.`);
    for (const a of fn.args.slice(0, fn.required)) if (!(a.name in body)) throw bad(`Missing argument ${a.name}.`);

    const values: unknown[] = [];
    const args = fn.args
      .filter((a) => a.name in body)
      .map((a) => {
        const v = body[a.name];
        const json = a.type === 'json' || a.type === 'jsonb';
        values.push(v === null || v === undefined ? null : json ? JSON.stringify(v) : v);
        return `${ident(a.name)} => $${values.length}::${a.type}`;
      });
    const call = `public.${ident(fn.name)}(${args.join(', ')})`;
    const sql = fn.returnsSet
      ? `select coalesce(json_agg(f), '[]'::json) j from ${call} f`
      : fn.returnType === 'void'
        ? `select ${call}, null::json j`
        : `select to_json(${call}) j`;
    const json = await asUser(req.who, async (c) => (await c.query(sql, values)).rows[0].j as string | null);
    return reply.type('application/json').send(json ?? 'null');
  });
}
