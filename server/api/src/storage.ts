// Files (photos and avatars), kept on the server's disk at <STORAGE_DIR>/<bucket>/<path>.
//
//   POST   /storage/<bucket>/<path>?upsert=true   body: the image bytes, Content-Type image/jpeg|png|webp
//   GET    /storage/<bucket>/<path>
//   DELETE /storage/<bucket>   { "paths": ["<path>", ...] }
//
// Each file has a row in storage.objects, written and read as the person asking, so the storage
// rules from the migrations decide who may add, see or remove it (as they did on Supabase).
import { createReadStream } from 'node:fs';
import { mkdir, rename, rm, stat, writeFile } from 'node:fs/promises';
import { randomBytes } from 'node:crypto';
import path from 'node:path';
import type { FastifyInstance, FastifyRequest } from 'fastify';
import { needUser } from './auth.ts';
import { catalog, type Bucket } from './catalog.ts';
import { asUser } from './db.ts';
import { ApiError, bad } from './errors.ts';
import { config } from './config.ts';

const SAFE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,120}(\/[A-Za-z0-9][A-Za-z0-9._-]{0,120}){0,4}$/;
const MAX_UPLOAD = 6 * 1024 * 1024;

function bucketOf(req: FastifyRequest): Bucket {
  const b = catalog.buckets.get((req.params as { bucket: string }).bucket);
  if (!b) throw bad('Unknown bucket.');
  return b;
}

function nameOf(raw: unknown): string {
  const name = typeof raw === 'string' ? raw : '';
  if (!SAFE.test(name) || name.includes('..')) throw bad('Bad file name.');
  return name;
}

function diskPath(bucket: string, name: string): string {
  const root = path.resolve(config.storageDir, bucket);
  const p = path.resolve(root, name);
  if (!p.startsWith(root + path.sep)) throw bad('Bad file name.');
  return p;
}

// what the bytes really are (so nothing but images can be stored and served back)
function sniff(b: Buffer): string | null {
  if (b.length > 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b.length > 8 && b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (b.length > 12 && b.toString('latin1', 0, 4) === 'RIFF' && b.toString('latin1', 8, 12) === 'WEBP') return 'image/webp';
  return null;
}

const TYPES: Record<string, string> = { jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', webp: 'image/webp' };

export function storageRoutes(app: FastifyInstance) {
  app.addContentTypeParser(['image/jpeg', 'image/png', 'image/webp', 'application/octet-stream'], { parseAs: 'buffer', bodyLimit: MAX_UPLOAD }, (_req, body, done) =>
    done(null, body),
  );

  app.post('/storage/:bucket/*', { bodyLimit: MAX_UPLOAD }, async (req) => {
    const who = needUser(req);
    const bucket = bucketOf(req);
    const name = nameOf((req.params as Record<string, string>)['*']);
    const body = req.body;
    if (!Buffer.isBuffer(body) || !body.length) throw bad('No file.');
    const mime = sniff(body);
    if (!mime || (bucket.mimeTypes && !bucket.mimeTypes.includes(mime))) throw new ApiError(415, 'invalid_mime_type', 'That kind of file is not allowed here.');
    if (bucket.sizeLimit && body.length > bucket.sizeLimit) throw new ApiError(413, 'too_big', 'That file is too big.');
    const upsert = (req.query as Record<string, string>).upsert === 'true';
    const file = diskPath(bucket.id, name);
    await asUser(who, async (c) => {
      await c.query(
        `insert into storage.objects (bucket_id, name, owner, owner_id, metadata) values ($1, $2, $3::uuid, $5, $4::jsonb)` +
          (upsert ? ` on conflict (bucket_id, name) do update set owner = excluded.owner, owner_id = excluded.owner_id, metadata = excluded.metadata, updated_at = now()` : ''),
        [bucket.id, name, who.id, JSON.stringify({ mimetype: mime, size: body.length }), who.id],
      );
      // the row only counts once the file is safely on disk (written aside, then moved into place)
      await mkdir(path.dirname(file), { recursive: true });
      const tmp = `${file}.${randomBytes(6).toString('hex')}.part`;
      await writeFile(tmp, body);
      await rename(tmp, file);
    });
    return { key: `${bucket.id}/${name}` };
  });

  app.get('/storage/:bucket/*', async (req, reply) => {
    const bucket = bucketOf(req);
    const name = nameOf((req.params as Record<string, string>)['*']);
    const row = await asUser(req.who, async (c) =>
      (await c.query(`select metadata ->> 'mimetype' mime from storage.objects where bucket_id = $1 and name = $2`, [bucket.id, name])).rows[0],
    );
    if (!row) throw new ApiError(404, 'not_found', 'Not found.');
    const file = diskPath(bucket.id, name);
    const st = await stat(file).catch(() => null);
    if (!st?.isFile()) throw new ApiError(404, 'not_found', 'Not found.');
    const type = row.mime || TYPES[path.extname(name).slice(1).toLowerCase()] || 'application/octet-stream';
    return reply
      .header('content-type', type)
      .header('content-length', st.size)
      .header('x-content-type-options', 'nosniff')
      .header('cache-control', bucket.public ? 'public, max-age=86400' : 'private, no-store')
      .send(createReadStream(file));
  });

  app.delete('/storage/:bucket', async (req) => {
    const who = needUser(req);
    const bucket = bucketOf(req);
    const paths = (req.body as { paths?: unknown } | undefined)?.paths;
    if (!Array.isArray(paths) || !paths.length || paths.length > 100) throw bad('Say which files to remove.');
    const names = paths.map(nameOf);
    const gone = await asUser(who, async (c) =>
      (await c.query(`delete from storage.objects where bucket_id = $1 and name = any($2::text[]) returning name`, [bucket.id, names])).rows.map((r) => r.name as string),
    );
    for (const n of gone) await rm(diskPath(bucket.id, n), { force: true });
    return { deleted: gone };
  });
}
