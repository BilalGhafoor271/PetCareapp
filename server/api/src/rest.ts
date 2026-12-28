// Reading and writing the app's tables, as the signed-in person (Row Level Security decides rows).
//
//   POST /db/select  { table, columns?, embed?, where?, or?, order?, limit?, single? }
//   POST /db/insert  { table, rows, upsert?, onConflict?, ignoreDuplicates?, returning?, single? }
//   POST /db/update  { table, values, where, returning? }
//   POST /db/delete  { table, where, returning? }
//
// A filter is { column, op, value } with op one of eq, neq, lt, lte, gt, gte, in, not_in, is.
// Results are JSON built by Postgres (same formatting as Supabase gave).
import type { FastifyInstance } from 'fastify';
import { APP_TABLES, catalog, type Column, type Table } from './catalog.ts';
import { asUser, ident, type Tx } from './db.ts';
import { ApiError, bad } from './errors.ts';

type Filter = { column: string; op: string; value: unknown };
const OPS: Record<string, string> = { eq: '=', neq: '<>', lt: '<', lte: '<=', gt: '>', gte: '>=' };
const MAX_LIMIT = 1000;

function table(name: unknown): [string, Table] {
  if (typeof name !== 'string' || !APP_TABLES.has(name)) throw bad('Unknown table.');
  const t = catalog.tables.get(name);
  if (!t) throw bad('Unknown table.');
  return [name, t];
}

function column(t: Table, name: unknown): [string, Column] {
  const c = typeof name === 'string' ? t.columns.get(name) : undefined;
  if (!c) throw bad(`Unknown column ${String(name).slice(0, 40)}.`);
  return [name as string, c];
}

/** Collects parameters; each value is cast to the column's type. */
class Params {
  values: unknown[] = [];
  add(v: unknown, c: Column): string {
    this.values.push(v === null || v === undefined ? null : c.json ? JSON.stringify(v) : v);
    return `$${this.values.length}::${c.type}`;
  }
  addArray(v: unknown[], c: Column): string {
    this.values.push(v);
    return `$${this.values.length}::${c.type}[]`;
  }
}

function where(t: Table, p: Params, filters: unknown, any: unknown): string {
  const parts: string[] = [];
  const one = (f: Filter) => {
    if (!f || typeof f !== 'object') throw bad('Bad filter.');
    const [name, c] = column(t, f.column);
    const col = `t.${ident(name)}`;
    if (f.op in OPS) {
      if (f.value === null || f.value === undefined) throw bad('Use "is" to compare with null.');
      return `${col} ${OPS[f.op]} ${p.add(f.value, c)}`;
    }
    if (f.op === 'in' || f.op === 'not_in') {
      if (!Array.isArray(f.value) || f.value.length > 1000 || c.array || c.json) throw bad('Bad list filter.');
      const list = p.addArray(f.value, c);
      return f.op === 'in' ? `${col} = any(${list})` : `not (${col} = any(${list}))`;
    }
    if (f.op === 'is') {
      if (f.value === null) return `${col} is null`;
      if (f.value === true) return `${col} is true`;
      if (f.value === false) return `${col} is false`;
      throw bad('"is" takes null, true or false.');
    }
    throw bad('Unknown filter.');
  };
  if (filters !== undefined) {
    if (!Array.isArray(filters) || filters.length > 20) throw bad('Bad filters.');
    for (const f of filters) parts.push(one(f));
  }
  if (any !== undefined) {
    if (!Array.isArray(any) || !any.length || any.length > 20) throw bad('Bad "or" filters.');
    parts.push('(' + any.map((f) => one(f)).join(' or ') + ')');
  }
  return parts.length ? 'where ' + parts.join(' and ') : '';
}

const rowsOf = async (c: Tx, sql: string, values: unknown[]): Promise<string> => (await c.query(sql, values)).rows[0].j as string;

/** Applies "single" to a JSON array: one row (or null for maybe), else an error like Supabase's. */
function single(json: string, mode: unknown): string {
  if (mode !== 'one' && mode !== 'maybe') return json;
  const rows = JSON.parse(json) as unknown[];
  if (rows.length === 1) return JSON.stringify(rows[0]);
  if (rows.length === 0 && mode === 'maybe') return 'null';
  throw new ApiError(406, 'PGRST116', rows.length ? 'More than one row came back.' : 'Nothing found.');
}

function rowsBody(b: Record<string, unknown>): Record<string, unknown>[] {
  const rows = Array.isArray(b.rows) ? b.rows : [b.rows];
  if (!rows.length || rows.length > 500) throw bad('Send between 1 and 500 rows.');
  for (const r of rows) if (!r || typeof r !== 'object' || Array.isArray(r)) throw bad('Each row must be an object.');
  return rows as Record<string, unknown>[];
}

const returning = (b: Record<string, unknown>) => b.returning === true || b.single === 'one' || b.single === 'maybe';

export function restRoutes(app: FastifyInstance) {
  app.post('/db/select', async (req, reply) => {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const [name, t] = table(b.table);
    const p = new Params();
    const cols: string[] = [];
    if (b.columns === undefined || b.columns === '*') cols.push('t.*');
    else if (Array.isArray(b.columns) && b.columns.length) for (const c of b.columns) cols.push(`t.${ident(column(t, c)[0])}`);
    else throw bad('Bad columns.');
    if (b.embed !== undefined) {
      if (!Array.isArray(b.embed) || b.embed.length > 3) throw bad('Bad embed.');
      for (const child of b.embed) {
        const link = typeof child === 'string' && APP_TABLES.has(child) ? t.children.get(child) : undefined;
        if (!link) throw bad('Unknown embed.');
        const on = link.childCols.map((cc, i) => `e.${ident(cc)} = t.${ident(link.parentCols[i])}`).join(' and ');
        cols.push(`(select coalesce(json_agg(e), '[]'::json) from public.${ident(child)} e where ${on}) as ${ident(child)}`);
      }
    }
    const filter = where(t, p, b.where, b.or);
    const order: string[] = [];
    if (b.order !== undefined) {
      if (!Array.isArray(b.order) || b.order.length > 4) throw bad('Bad order.');
      for (const o of b.order as { column: unknown; ascending?: unknown; nullsFirst?: unknown }[]) {
        const asc = o.ascending !== false;
        order.push(`t.${ident(column(t, o.column)[0])} ${asc ? 'asc' : 'desc'} nulls ${o.nullsFirst === true || (o.nullsFirst === undefined && !asc) ? 'first' : 'last'}`);
      }
    }
    const limit = b.limit === undefined ? MAX_LIMIT : Number(b.limit);
    if (!Number.isInteger(limit) || limit < 1 || limit > MAX_LIMIT) throw bad('Bad limit.');
    const sql = `select coalesce(json_agg(to_jsonb(r) - '__n' order by r.__n), '[]'::json) j from (
                   select ${cols.join(', ')}, row_number() over (${order.length ? 'order by ' + order.join(', ') : ''}) __n
                     from public.${ident(name)} t ${filter}
                    ${order.length ? 'order by ' + order.join(', ') : ''} limit ${limit}) r`;
    const json = await asUser(req.who, (c) => rowsOf(c, sql, p.values));
    return reply.type('application/json').send(single(json, b.single));
  });

  app.post('/db/insert', async (req, reply) => {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const [name, t] = table(b.table);
    const rows = rowsBody(b);
    const names = [...new Set(rows.flatMap((r) => Object.keys(r)))];
    if (!names.length) throw bad('Rows are empty.');
    const cols = names.map((n) => column(t, n));
    const p = new Params();
    const values = rows.map((r) => '(' + cols.map(([n, c]) => (n in r ? p.add(r[n], c) : 'default')).join(', ') + ')');
    let conflict = '';
    if (b.upsert === true || b.ignoreDuplicates === true) {
      const keys = b.onConflict === undefined ? t.primaryKey : (b.onConflict as unknown[]).map((k) => column(t, k)[0]);
      if (!keys.length) throw bad('No key to match rows on.');
      const update = names.filter((n) => !keys.includes(n));
      conflict =
        `on conflict (${keys.map(ident).join(', ')}) ` +
        (b.ignoreDuplicates === true || !update.length ? 'do nothing' : 'do update set ' + update.map((n) => `${ident(n)} = excluded.${ident(n)}`).join(', '));
    }
    const ins = `insert into public.${ident(name)} as t (${names.map(ident).join(', ')}) values ${values.join(', ')} ${conflict}`;
    if (!returning(b)) {
      await asUser(req.who, (c) => c.query(ins, p.values));
      return reply.status(201).send({ ok: true });
    }
    const json = await asUser(req.who, (c) => rowsOf(c, `with w as (${ins} returning *) select coalesce(json_agg(w), '[]'::json) j from w`, p.values));
    return reply.status(201).type('application/json').send(single(json, b.single));
  });

  app.post('/db/update', async (req, reply) => {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const [name, t] = table(b.table);
    const v = b.values as Record<string, unknown> | undefined;
    if (!v || typeof v !== 'object' || Array.isArray(v) || !Object.keys(v).length) throw bad('Nothing to change.');
    if (!Array.isArray(b.where) || !b.where.length) throw bad('Say which rows to change.');
    const p = new Params();
    const set = Object.entries(v).map(([n, val]) => {
      const [col, c] = column(t, n);
      return `${ident(col)} = ${p.add(val, c)}`;
    });
    const upd = `update public.${ident(name)} as t set ${set.join(', ')} ${where(t, p, b.where, b.or)}`;
    if (!returning(b)) {
      await asUser(req.who, (c) => c.query(upd, p.values));
      return { ok: true };
    }
    const json = await asUser(req.who, (c) => rowsOf(c, `with w as (${upd} returning t.*) select coalesce(json_agg(w), '[]'::json) j from w`, p.values));
    return reply.type('application/json').send(single(json, b.single));
  });

  app.post('/db/delete', async (req, reply) => {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const [name, t] = table(b.table);
    if (!Array.isArray(b.where) || !b.where.length) throw bad('Say which rows to delete.');
    const p = new Params();
    const del = `delete from public.${ident(name)} as t ${where(t, p, b.where, b.or)}`;
    if (!returning(b)) {
      await asUser(req.who, (c) => c.query(del, p.values));
      return { ok: true };
    }
    const json = await asUser(req.who, (c) => rowsOf(c, `with w as (${del} returning t.*) select coalesce(json_agg(w), '[]'::json) j from w`, p.values));
    return reply.type('application/json').send(json);
  });
}
