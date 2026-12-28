// Test setup: a fresh database "petlee_test" built with db/apply.sh, and the API in-process.
// Needs a local Postgres where TEST_PG* can create databases, for example:
//   TEST_PGHOST=/tmp TEST_PGPORT=5432 TEST_PGUSER=postgres npm test
import { execFileSync } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import type { FastifyInstance } from 'fastify';

const host = process.env.TEST_PGHOST ?? 'localhost';
const port = process.env.TEST_PGPORT ?? '5432';
const admin = process.env.TEST_PGUSER ?? 'postgres';
const psql = process.env.PSQL ?? 'psql';
const DB = 'petlee_test';

const pgEnv = { ...process.env, PGHOST: host, PGPORT: port, PGUSER: admin, PSQL: psql };

/** SQL as the database owner (for setting up test data the app could not create itself). */
export function sql(query: string): string {
  return execFileSync(psql, ['-XAtq', '-v', 'ON_ERROR_STOP=1', '-d', DB, '-c', query], { env: pgEnv, encoding: 'utf8' }).trim();
}

let app: FastifyInstance | null = null;

export async function start(opts: { live?: boolean } = {}): Promise<FastifyInstance> {
  execFileSync(psql, ['-XAtq', '-d', 'postgres', '-c', `drop database if exists ${DB} with (force)`, '-c', `create database ${DB}`], { env: pgEnv });
  execFileSync('bash', [path.join(import.meta.dirname, '../../db/apply.sh')], { env: { ...pgEnv, PGDATABASE: DB }, stdio: 'ignore' });
  const socket = host.startsWith('/');
  process.env.DATABASE_URL = socket
    ? `postgres://petlee_api@/${DB}?host=${encodeURIComponent(host)}&port=${port}`
    : `postgres://petlee_api@${host}:${port}/${DB}`;
  process.env.JWT_SECRET = 'test-secret-test-secret-test-secret-0123';
  process.env.STORAGE_DIR = mkdtempSync(path.join(tmpdir(), 'petlee-storage-'));
  process.env.OPENROUTER_API_KEY = 'test-key';
  const { buildApp } = await import('../src/app.ts');
  app = await buildApp({ logger: process.env.TEST_LOG === '1', live: opts.live });
  return app;
}

export async function stop() {
  await app?.close();
  const { pool } = await import('../src/db.ts');
  await pool.end();
}

export type Session = { access_token: string; refresh_token: string; user: { id: string; email: string } };

let n = 0;
/** A new account; returns its session. */
export async function signUp(a: FastifyInstance, name = 'Tester'): Promise<Session & { password: string }> {
  const email = `pawpilot.aitest.${Date.now()}.${++n}@example.com`;
  const password = 'Secret-pass-123';
  const r = await a.inject({ method: 'POST', url: '/auth/signup', payload: { email, password, name } });
  if (r.statusCode !== 200) throw new Error(`signup ${r.statusCode} ${r.body}`);
  return { ...r.json(), password };
}

/** A request as [s] (or signed out). */
export function call(a: FastifyInstance, s: Session | null, method: 'GET' | 'POST' | 'DELETE', url: string, payload?: unknown) {
  return a.inject({
    method,
    url,
    payload: payload as object | undefined,
    headers: s ? { authorization: `Bearer ${s.access_token}` } : {},
  });
}
