import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import type { FastifyInstance } from 'fastify';
import { call, signUp, start, stop, type Session } from './helpers.ts';

let app: FastifyInstance;
let a: Session, b: Session;
before(async () => {
  app = await start({ live: false });
  a = await signUp(app, 'Sara');
  b = await signUp(app, 'Ali');
});
after(stop);

test('synced stores: upsert and read back, only ever your own', async () => {
  const row = { user_id: a.user.id, store_key: 'pets', data: { pets: [{ id: 'p_milo', name: 'Milo' }] }, updated_at: '2026-12-28T10:00:00.000Z' };
  assert.equal((await call(app, a, 'POST', '/db/insert', { table: 'user_stores', rows: [row], upsert: true, onConflict: ['user_id', 'store_key'] })).statusCode, 201);
  row.data.pets[0].name = 'Milo B';
  assert.equal((await call(app, a, 'POST', '/db/insert', { table: 'user_stores', rows: [row], upsert: true, onConflict: ['user_id', 'store_key'] })).statusCode, 201);
  const mine = (await call(app, a, 'POST', '/db/select', { table: 'user_stores', columns: ['store_key', 'data', 'updated_at'] })).json();
  assert.equal(mine.length, 1);
  assert.equal(mine[0].data.pets[0].name, 'Milo B');
  assert.match(mine[0].updated_at, /^2026-12-28T10:00:00(\.0+)?\+00:00$/);
  assert.deepEqual((await call(app, b, 'POST', '/db/select', { table: 'user_stores' })).json(), []);
  const steal = await call(app, b, 'POST', '/db/insert', { table: 'user_stores', rows: { user_id: a.user.id, store_key: 'money', data: {} } });
  assert.equal(steal.statusCode, 403);
  assert.equal((await call(app, null, 'POST', '/db/select', { table: 'user_stores' })).statusCode, 403, 'signed out: not allowed at all');
});

test('lost and found: report with sightings embedded, the "or" filter, update and delete', async () => {
  const ins = await call(app, a, 'POST', '/db/insert', {
    table: 'lost_found',
    rows: { user_id: a.user.id, kind: 'lost', name: 'Milo', species: 'dog', area: 'Oak Street', lat: 40.7, lng: -74.0, status: 'open' },
    single: 'one',
  });
  assert.equal(ins.statusCode, 201, ins.body);
  const id = ins.json().id;
  assert.equal((await call(app, b, 'POST', '/db/insert', { table: 'lost_found_sightings', rows: { report_id: id, by_name: 'Ali', text: 'Near the bakery' } })).statusCode, 201);
  const since = new Date(Date.now() - 30 * 864e5).toISOString();
  const list = (
    await call(app, b, 'POST', '/db/select', {
      table: 'lost_found',
      embed: ['lost_found_sightings'],
      or: [{ column: 'status', op: 'eq', value: 'open' }, { column: 'updated_at', op: 'gte', value: since }],
      order: [{ column: 'created_at', ascending: false }],
      limit: 300,
    })
  ).json();
  assert.equal(list.length, 1);
  assert.equal(list[0].lost_found_sightings.length, 1);
  assert.equal(list[0].lost_found_sightings[0].text, 'Near the bakery');
  // only the owner can change or remove it
  await call(app, b, 'POST', '/db/update', { table: 'lost_found', values: { status: 'reunited' }, where: [{ column: 'id', op: 'eq', value: id }] });
  assert.equal((await call(app, a, 'POST', '/db/select', { table: 'lost_found', where: [{ column: 'id', op: 'eq', value: id }], single: 'one' })).json().status, 'open');
  const upd = await call(app, a, 'POST', '/db/update', { table: 'lost_found', values: { status: 'reunited' }, where: [{ column: 'id', op: 'eq', value: id }] });
  assert.equal(upd.statusCode, 200, upd.body);
  assert.equal((await call(app, b, 'POST', '/db/select', { table: 'lost_found', columns: ['status'], where: [{ column: 'id', op: 'eq', value: id }], single: 'one' })).json().status, 'reunited');
  const badStatus = await call(app, a, 'POST', '/db/update', { table: 'lost_found', values: { status: 'nonsense' }, where: [{ column: 'id', op: 'eq', value: id }] });
  assert.equal(badStatus.statusCode, 400, 'database checks still apply');
  await call(app, a, 'POST', '/db/delete', { table: 'lost_found', where: [{ column: 'id', op: 'eq', value: id }] });
  assert.equal((await call(app, a, 'POST', '/db/select', { table: 'lost_found', where: [{ column: 'id', op: 'eq', value: id }], single: 'maybe' })).body, 'null');
});

test('shared pets: publish, then unpublish all but the ones kept (not_in)', async () => {
  const rows = ['p_milo', 'p_luna', 'p_max'].map((pet_id) => ({ owner_id: a.user.id, pet_id, data: { name: pet_id } }));
  assert.equal((await call(app, a, 'POST', '/db/insert', { table: 'shared_pets', rows, upsert: true, onConflict: ['owner_id', 'pet_id'] })).statusCode, 201);
  await call(app, a, 'POST', '/db/delete', {
    table: 'shared_pets',
    where: [{ column: 'owner_id', op: 'eq', value: a.user.id }, { column: 'pet_id', op: 'not_in', value: ['p_milo'] }],
  });
  const left = (await call(app, a, 'POST', '/db/select', { table: 'shared_pets', columns: ['pet_id'] })).json();
  assert.deepEqual(left.map((r: { pet_id: string }) => r.pet_id), ['p_milo']);
});

test('ignoreDuplicates (blocking twice) and "in" filters', async () => {
  for (let i = 0; i < 2; i++) {
    const r = await call(app, a, 'POST', '/db/insert', { table: 'user_blocks', rows: { user_id: a.user.id, blocked_id: b.user.id }, ignoreDuplicates: true });
    assert.equal(r.statusCode, 201, r.body);
  }
  await call(app, a, 'POST', '/rpc/set_username', { p_username: 'sara' + Date.now().toString().slice(-5) });
  const profiles = (await call(app, b, 'POST', '/db/select', { table: 'profiles', columns: ['id', 'username'], where: [{ column: 'id', op: 'in', value: [a.user.id] }] })).json();
  assert.equal(profiles.length, 1);
});

test('functions: rows, values and void; internal and unknown ones refused; grants respected', async () => {
  const chats = await call(app, a, 'POST', '/rpc/my_chats', {});
  assert.equal(chats.statusCode, 200, chats.body);
  assert.ok(Array.isArray(chats.json()));
  assert.equal((await call(app, null, 'POST', '/rpc/email_registered', { p_email: a.user.email })).json(), true);
  assert.equal((await call(app, null, 'POST', '/rpc/email_registered', { p_email: 'nobody@example.com' })).json(), false);
  assert.equal((await call(app, a, 'POST', '/rpc/agree_rules', {})).body, 'null');
  assert.equal((await call(app, a, 'POST', '/rpc/_me', {})).statusCode, 400, 'helpers starting with _ stay internal');
  assert.equal((await call(app, a, 'POST', '/rpc/touch_updated_at', {})).statusCode, 400, 'trigger functions are not callable');
  assert.equal((await call(app, a, 'POST', '/rpc/pg_sleep', {})).statusCode, 400);
  assert.equal((await call(app, a, 'POST', '/rpc/my_chats', { p_evil: 1 })).statusCode, 400, 'unknown arguments');
  assert.equal((await call(app, null, 'POST', '/rpc/ai_take', { p_limit: 30 })).statusCode, 403, 'signed out cannot use the AI quota');
  const err = await call(app, a, 'POST', '/rpc/set_username', { p_username: 'x' });
  assert.equal(err.statusCode, 400);
  assert.match(err.json().error.message, /3 to 20 letters/, "the database's own message is passed on");
});

test('requests are checked: unknown tables and columns, writes without a filter', async () => {
  assert.equal((await call(app, a, 'POST', '/db/select', { table: 'app_admins' })).statusCode, 400, 'only the app tables');
  assert.equal((await call(app, a, 'POST', '/db/select', { table: 'user_stores', columns: ['data; drop table x'] })).statusCode, 400);
  assert.equal((await call(app, a, 'POST', '/db/select', { table: 'user_stores', where: [{ column: 'store_key', op: 'eq', value: "x' or 1=1 --" }] })).json().length, 0);
  assert.equal((await call(app, a, 'POST', '/db/delete', { table: 'user_stores' })).statusCode, 400);
  assert.equal((await call(app, a, 'POST', '/db/update', { table: 'user_stores', values: { data: {} } })).statusCode, 400);
});
