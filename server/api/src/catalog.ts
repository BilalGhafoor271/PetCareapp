// What the database has (tables, columns, keys, functions, buckets), read from Postgres itself.
// Every table, column and function name in a request is checked against this before it is put
// into SQL, and each value is sent as a parameter cast to the column's own type.
import { pool } from './db.ts';

export type Column = { type: string; json: boolean; array: boolean };
export type Table = { columns: Map<string, Column>; primaryKey: string[]; children: Map<string, { childCols: string[]; parentCols: string[] }> };
export type Func = { name: string; returnsSet: boolean; returnType: string; args: { name: string; type: string }[]; required: number };
export type Bucket = { id: string; public: boolean; sizeLimit: number | null; mimeTypes: string[] | null };

/** The tables the app reads and writes directly. Everything else goes through functions. */
export const APP_TABLES = new Set([
  'user_stores', 'lost_found', 'lost_found_sightings', 'breed_listings', 'avatars', 'shared_pets',
  'pet_actions', 'profiles', 'messages', 'user_blocks', 'reports',
]);

export const catalog = {
  tables: new Map<string, Table>(),
  funcs: new Map<string, Func>(),
  buckets: new Map<string, Bucket>(),
  loadedAt: 0,
};

export async function loadCatalog() {
  const cols = await pool.query(`
    select c.relname tbl, a.attname col, format_type(a.atttypid, a.atttypmod) typ
      from pg_attribute a join pg_class c on c.oid = a.attrelid
     where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped
     order by c.relname, a.attnum`);
  const pks = await pool.query(`
    select c.relname tbl, array_agg(a.attname::text order by k.ord) cols
      from pg_constraint con join pg_class c on c.oid = con.conrelid
      cross join lateral unnest(con.conkey) with ordinality k(att, ord)
      join pg_attribute a on a.attrelid = c.oid and a.attnum = k.att
     where con.contype = 'p' and c.relnamespace = 'public'::regnamespace
     group by c.relname`);
  const fks = await pool.query(`
    select ch.relname child, pa.relname parent,
           array_agg(ca.attname::text order by k.ord) child_cols, array_agg(pa_a.attname::text order by k.ord) parent_cols
      from pg_constraint con
      join pg_class ch on ch.oid = con.conrelid join pg_class pa on pa.oid = con.confrelid
      cross join lateral unnest(con.conkey, con.confkey) with ordinality k(c_att, p_att, ord)
      join pg_attribute ca on ca.attrelid = ch.oid and ca.attnum = k.c_att
      join pg_attribute pa_a on pa_a.attrelid = pa.oid and pa_a.attnum = k.p_att
     where con.contype = 'f' and ch.relnamespace = 'public'::regnamespace and pa.relnamespace = 'public'::regnamespace
     group by con.oid, ch.relname, pa.relname`);
  const fns = await pool.query(`
    select p.proname, p.proretset, format_type(p.prorettype, null) rettype, p.pronargs, p.pronargdefaults,
           coalesce(p.proargnames, '{}') argnames, coalesce(p.proargmodes::text[], '{}') argmodes,
           array(select format_type(t, null) from unnest(coalesce(p.proallargtypes, p.proargtypes::oid[])) t) argtypes
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.proname !~ '^_' and p.prorettype <> 'trigger'::regtype and p.prokind = 'f'`);
  const bks = await pool.query(`select id, public, file_size_limit, allowed_mime_types from storage.buckets`);

  const tables = new Map<string, Table>();
  for (const r of cols.rows) {
    let t = tables.get(r.tbl);
    if (!t) tables.set(r.tbl, (t = { columns: new Map(), primaryKey: [], children: new Map() }));
    const typ = r.typ as string;
    t.columns.set(r.col, { type: typ, json: typ === 'json' || typ === 'jsonb', array: typ.endsWith('[]') });
  }
  for (const r of pks.rows) {
    const t = tables.get(r.tbl);
    if (t) t.primaryKey = r.cols;
  }
  for (const r of fks.rows) {
    const parent = tables.get(r.parent);
    if (parent && !parent.children.has(r.child)) parent.children.set(r.child, { childCols: r.child_cols, parentCols: r.parent_cols });
  }

  const funcs = new Map<string, Func>();
  for (const r of fns.rows) {
    const modes: string[] = r.argmodes;
    const names: string[] = r.argnames;
    const types: string[] = r.argtypes;
    const args: { name: string; type: string }[] = [];
    for (let i = 0; i < types.length; i++) {
      const mode = modes.length ? modes[i] : 'i';
      if (mode === 'i' || mode === 'b' || mode === 'v') args.push({ name: names[i] ?? '', type: types[i] });
    }
    funcs.set(r.proname, { name: r.proname, returnsSet: r.proretset, returnType: r.rettype, args, required: r.pronargs - r.pronargdefaults });
  }

  const buckets = new Map<string, Bucket>();
  for (const r of bks.rows) buckets.set(r.id, { id: r.id, public: r.public, sizeLimit: r.file_size_limit == null ? null : Number(r.file_size_limit), mimeTypes: r.allowed_mime_types });

  catalog.tables = tables;
  catalog.funcs = funcs;
  catalog.buckets = buckets;
  catalog.loadedAt = Date.now();
}
