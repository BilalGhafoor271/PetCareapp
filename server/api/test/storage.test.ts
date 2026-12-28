import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import path from 'node:path';
import type { FastifyInstance } from 'fastify';
import { signUp, sql, start, stop, type Session } from './helpers.ts';

let app: FastifyInstance;
let a: Session, b: Session;
before(async () => {
  app = await start({ live: false });
  a = await signUp(app);
  b = await signUp(app);
});
after(stop);

const JPEG = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(200, 7)]);
const auth = (s: Session | null) => (s ? { authorization: `Bearer ${s.access_token}` } : {});
const upload = (s: Session | null, url: string, body: Buffer, type = 'image/jpeg') =>
  app.inject({ method: 'POST', url, payload: body, headers: { 'content-type': type, ...auth(s) } });
const download = (s: Session | null, url: string) => app.inject({ method: 'GET', url, headers: auth(s) });

test('lost-pet photo: owner uploads into own folder, others signed in can see it, signed out cannot', async () => {
  const key = `${a.user.id}/report1.jpg`;
  const up = await upload(a, `/storage/lost-photos/${key}?upsert=true`, JPEG);
  assert.equal(up.statusCode, 200, up.body);
  assert.equal(up.json().key, `lost-photos/${key}`);
  assert.ok(existsSync(path.join(process.env.STORAGE_DIR!, 'lost-photos', key)));
  assert.equal((await upload(a, `/storage/lost-photos/${key}?upsert=true`, JPEG)).statusCode, 200, 'upsert replaces');
  assert.equal((await upload(a, `/storage/lost-photos/${key}`, JPEG)).statusCode, 409, 'no upsert: already there');
  const got = await download(b, `/storage/lost-photos/${key}`);
  assert.equal(got.statusCode, 200);
  assert.equal(got.headers['content-type'], 'image/jpeg');
  assert.ok(got.rawPayload.equals(JPEG));
  assert.equal((await download(null, `/storage/lost-photos/${key}`)).statusCode, 404);
});

test("nobody can put files in someone else's folder, or upload anything but images", async () => {
  assert.equal((await upload(b, `/storage/lost-photos/${a.user.id}/x.jpg`, JPEG)).statusCode, 403);
  assert.equal((await upload(null, `/storage/lost-photos/${a.user.id}/x.jpg`, JPEG)).statusCode, 401);
  const html = Buffer.from('<html><script>alert(1)</script></html>');
  assert.equal((await upload(a, `/storage/lost-photos/${a.user.id}/x.jpg`, html)).statusCode, 415, 'bytes must really be an image');
  assert.equal((await upload(a, `/storage/lost-photos/${a.user.id}/../../etc/x.jpg`, JPEG)).statusCode, 400);
  assert.equal((await upload(a, `/storage/no-such-bucket/${a.user.id}/x.jpg`, JPEG)).statusCode, 400);
  const big = Buffer.concat([JPEG, Buffer.alloc(3_200_000)]);
  assert.equal((await upload(a, `/storage/lost-photos/${a.user.id}/big.jpg`, big)).statusCode, 413);
});

test('pet photos stay private to the owner (and carers)', async () => {
  const key = `${a.user.id}/p_milo.jpg`;
  assert.equal((await upload(a, `/storage/pet-photos/${key}?upsert=true`, JPEG)).statusCode, 200);
  assert.equal((await download(a, `/storage/pet-photos/${key}`)).statusCode, 200);
  assert.equal((await download(b, `/storage/pet-photos/${key}`)).statusCode, 404);
});

test('public avatars download signed out; remove deletes only your own files', async () => {
  sql(`insert into storage.objects (bucket_id, name, metadata) values ('avatars', 'test_av.webp', '{"mimetype":"image/webp"}')`);
  const { mkdir, writeFile } = await import('node:fs/promises');
  await mkdir(path.join(process.env.STORAGE_DIR!, 'avatars'), { recursive: true });
  await writeFile(path.join(process.env.STORAGE_DIR!, 'avatars', 'test_av.webp'), Buffer.from('RIFF0000WEBPVP8 '));
  const av = await download(null, '/storage/avatars/test_av.webp');
  assert.equal(av.statusCode, 200);
  assert.match(String(av.headers['cache-control']), /public/);

  const key = `${a.user.id}/report2.jpg`;
  await upload(a, `/storage/lost-photos/${key}`, JPEG);
  const del = (s: Session) => app.inject({ method: 'DELETE', url: '/storage/lost-photos', payload: { paths: [key] }, headers: auth(s) });
  assert.deepEqual((await del(b)).json().deleted, [], "someone else's file is not removed");
  assert.deepEqual((await del(a)).json().deleted, [key]);
  assert.ok(!existsSync(path.join(process.env.STORAGE_DIR!, 'lost-photos', key)));
});
