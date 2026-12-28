// Database access. Every app request runs as the person asking (or as "anon" when signed out),
// inside one transaction, so the database's own security rules decide what they can see and do.
import pg from 'pg';
import { config } from './config.ts';

// json comes back as text: results are built as JSON by Postgres and passed on unchanged,
// so dates, numbers and nested data look exactly as they did from Supabase.
pg.types.setTypeParser(pg.types.builtins.JSON, (v) => v);

export const pool = new pg.Pool({ connectionString: config.databaseUrl, max: 20, idleTimeoutMillis: 30_000 });
pool.on('error', (e) => console.error('db pool:', e.message));

/** The signed-in person (from their token), or null when signed out. */
export type Who = { id: string; email: string; sid?: string; exp?: number } | null;

export type Tx = pg.PoolClient;

async function inTx<T>(setup: (c: Tx) => Promise<unknown>, fn: (c: Tx) => Promise<T>): Promise<T> {
  const c = await pool.connect();
  try {
    await c.query('begin');
    await setup(c);
    const r = await fn(c);
    await c.query('commit');
    return r;
  } catch (e) {
    await c.query('rollback').catch(() => {});
    throw e;
  } finally {
    c.release();
  }
}

/** Runs [fn] as [who]: role authenticated with their id and email, or role anon. */
export function asUser<T>(who: Who, fn: (c: Tx) => Promise<T>): Promise<T> {
  const claims = who ? JSON.stringify({ sub: who.id, email: who.email, role: 'authenticated' }) : '';
  return inTx(
    (c) =>
      c.query(
        `select set_config('role', $1, true), set_config('request.jwt.claims', $2, true), set_config('statement_timeout', '15s', true), set_config('TimeZone', 'UTC', true)`,
        [who ? 'authenticated' : 'anon', claims],
      ),
    fn,
  );
}

/** Runs [fn] as the API itself: only the auth tables (sign-in), never app data. */
export function asApi<T>(fn: (c: Tx) => Promise<T>): Promise<T> {
  return inTx((c) => c.query(`select set_config('statement_timeout', '15s', true), set_config('TimeZone', 'UTC', true)`), fn);
}

/** "name" -> "\"name\"" for identifiers already checked against the database's own list. */
export const ident = (s: string) => '"' + s.replaceAll('"', '""') + '"';
