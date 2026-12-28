// Logins: sign up, log in, refresh, log out, change password, and a forgotten password reset by a
// link sent by email (the page behind the link is in reset.ts).
//
// Passwords are bcrypt hashes in auth.users, the same format Supabase used, so accounts copied from
// Supabase keep their passwords. A session is a short-lived signed token (1 hour) plus a refresh
// token (60 days, stored only as a hash, replaced on every use; reusing an old one ends the session).
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import { jwtVerify, SignJWT } from 'jose';
import type { FastifyInstance, FastifyRequest } from 'fastify';
import { config } from './config.ts';
import { asApi, type Tx, type Who } from './db.ts';
import { ApiError, bad } from './errors.ts';
import { mailReady, sendMail, type Mail } from './mail.ts';

declare module 'fastify' {
  interface FastifyRequest {
    who: Who;
  }
}

export const sha = (s: string) => createHash('sha256').update(s).digest('hex');
const EMAIL = /^[^@\s]{1,64}@[^@\s]{1,190}\.[^@\s]{1,24}$/;
const DUMMY = bcrypt.hashSync(randomBytes(16).toString('hex'), 10); // same work when there is no account

// "$2a$" like Supabase and Postgres's crypt() (username login checks passwords in SQL); the
// algorithm is the same as bcryptjs's default "$2b$".
export const hashPassword = async (p: string) => bcrypt.hash(p, (await bcrypt.genSalt(10)).replace(/^\$2b\$/, '$2a$'));

const tooManyTries = () => new ApiError(429, 'over_request_rate_limit', 'Too many tries. Wait a few minutes and try again.');

function email(v: unknown): string {
  const e = typeof v === 'string' ? v.trim().toLowerCase() : '';
  if (!EMAIL.test(e)) throw bad('Please check your email address.', 'email_address_invalid');
  return e;
}

export function password(v: unknown): string {
  // bcrypt reads at most 72 bytes
  if (typeof v !== 'string' || v.length < 8) throw bad('Choose a stronger password: at least 8 characters.', 'weak_password');
  if (Buffer.byteLength(v) > 72) throw bad('That password is too long: 72 characters at most.', 'weak_password');
  return v;
}

// ---------------------------------------------------------------- tokens

export type Session = { access_token: string; refresh_token: string; expires_at: number; user: { id: string; email: string } };

async function issue(c: Tx, user: { id: string; email: string }, family: string = randomUUID()): Promise<Session> {
  const refresh = randomBytes(32).toString('base64url');
  await c.query(
    `insert into auth.refresh_tokens (token_hash, user_id, family, expires_at) values ($1, $2, $3, now() + make_interval(days => $4))`,
    [sha(refresh), user.id, family, config.refreshDays],
  );
  const exp = Math.floor(Date.now() / 1000) + config.accessSeconds;
  const access = await new SignJWT({ email: user.email, role: 'authenticated', sid: family })
    .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
    .setSubject(user.id)
    .setIssuedAt()
    .setExpirationTime(exp)
    .sign(config.jwtSecret);
  return { access_token: access, refresh_token: refresh, expires_at: exp, user: { id: user.id, email: user.email } };
}

/** The person behind an "Authorization: Bearer <token>" header; null without one. */
export async function whoFrom(header: string | undefined): Promise<Who> {
  if (!header) return null;
  const token = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
  if (!token) throw new ApiError(401, 'bad_jwt', 'Please log in again.');
  try {
    const { payload } = await jwtVerify(token, config.jwtSecret, { algorithms: ['HS256'] });
    if (typeof payload.sub !== 'string' || typeof payload.email !== 'string') throw new Error('claims');
    return { id: payload.sub, email: payload.email, sid: typeof payload.sid === 'string' ? payload.sid : undefined, exp: payload.exp };
  } catch (e) {
    const expired = (e as { code?: string }).code === 'ERR_JWT_EXPIRED';
    throw new ApiError(401, expired ? 'jwt_expired' : 'bad_jwt', 'Please log in again.');
  }
}

export function needUser(req: FastifyRequest): NonNullable<Who> {
  if (!req.who) throw new ApiError(401, 'signin', 'Please log in first.');
  return req.who;
}

// ---------------------------------------------------------------- rate limits

async function count(c: Tx, kind: string, key: string, minutes: number): Promise<number> {
  const r = await c.query(`select count(*)::int n from auth.attempts where kind = $1 and key = $2 and at > now() - make_interval(mins => $3)`, [kind, key, minutes]);
  return r.rows[0].n;
}

const note = (c: Tx, kind: string, key: string) => c.query(`insert into auth.attempts (kind, key) values ($1, $2)`, [kind, key]);

/** Old attempts, used refresh tokens and expired codes (run every hour). */
export const cleanup = () =>
  asApi(async (c) => {
    await c.query(`delete from auth.attempts where at < now() - interval '1 day'`);
    await c.query(`delete from auth.reset_tokens where expires_at < now() - interval '1 day'`);
    await c.query(`delete from auth.refresh_tokens where expires_at < now() or revoked_at < now() - interval '7 days'`);
  });

// ---------------------------------------------------------------- routes

export function authRoutes(app: FastifyInstance) {
  app.post('/auth/signup', async (req) => {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const mail = email(b.email);
    const pass = password(b.password);
    const name = typeof b.name === 'string' ? b.name.trim().slice(0, 60) : '';
    const hash = await hashPassword(pass);
    return asApi(async (c) => {
      if ((await count(c, 'signup', 'ip:' + req.ip, 60)) >= 10) throw tooManyTries();
      await note(c, 'signup', 'ip:' + req.ip);
      const r = await c.query(
        `insert into auth.users (email, encrypted_password, email_confirmed_at, raw_user_meta_data, last_sign_in_at)
         values ($1, $2, now(), $3::jsonb, now())
         on conflict (lower(email)) do nothing
         returning id, email`,
        [mail, hash, JSON.stringify(name ? { name } : {})],
      );
      if (!r.rows.length) throw new ApiError(409, 'user_already_exists', 'An account with this email already exists. Log in instead.');
      return issue(c, r.rows[0]);
    });
  });

  app.post('/auth/login', async (req) => {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const mail = email(b.email);
    const pass = typeof b.password === 'string' ? b.password : '';
    const r = await asApi(async (c) => {
      if ((await count(c, 'login', mail, 15)) >= 10 || (await count(c, 'login', 'ip:' + req.ip, 15)) >= 50) throw tooManyTries();
      return (await c.query(`select id, email, encrypted_password, banned_until from auth.users where lower(email) = $1`, [mail])).rows[0];
    });
    const ok = await bcrypt.compare(pass, r?.encrypted_password ?? DUMMY);
    return asApi(async (c) => {
      if (!r || !ok) {
        await note(c, 'login', mail);
        await note(c, 'login', 'ip:' + req.ip);
        // committed on purpose (the error is returned below, after the transaction)
        return null;
      }
      if (r.banned_until && new Date(r.banned_until) > new Date()) throw new ApiError(403, 'user_banned', 'This account is blocked.');
      await c.query(`update auth.users set last_sign_in_at = now() where id = $1`, [r.id]);
      return issue(c, r);
    }).then((s) => {
      if (!s) throw new ApiError(400, 'invalid_credentials', 'Wrong email or password. Please try again.');
      return s;
    });
  });

  app.post('/auth/refresh', async (req) => {
    const token = (req.body as Record<string, unknown> | undefined)?.refresh_token;
    if (typeof token !== 'string' || !token) throw new ApiError(401, 'refresh_token_not_found', 'Please log in again.');
    const out = await asApi(async (c) => {
      const r = (
        await c.query(
          `select t.user_id, t.family, t.expires_at < now() expired, t.revoked_at, t.revoked_at > now() - interval '10 seconds' just_used,
                  u.email, u.banned_until > now() banned
             from auth.refresh_tokens t join auth.users u on u.id = t.user_id
            where t.token_hash = $1 for update of t`,
          [sha(token)],
        )
      ).rows[0];
      if (!r) return 'missing' as const;
      if (r.revoked_at) {
        // used twice: a quick retry is fine, anything else means the token was copied
        if (!r.just_used) await c.query(`update auth.refresh_tokens set revoked_at = now() where family = $1 and revoked_at is null`, [r.family]);
        return 'used' as const;
      }
      if (r.expired) return 'missing' as const;
      if (r.banned) return 'banned' as const;
      await c.query(`update auth.refresh_tokens set revoked_at = now() where token_hash = $1`, [sha(token)]);
      return issue(c, { id: r.user_id, email: r.email }, r.family);
    });
    if (out === 'missing') throw new ApiError(401, 'refresh_token_not_found', 'Please log in again.');
    if (out === 'used') throw new ApiError(401, 'refresh_token_already_used', 'Please log in again.');
    if (out === 'banned') throw new ApiError(403, 'user_banned', 'This account is blocked.');
    return out;
  });

  app.post('/auth/logout', async (req, reply) => {
    const token = (req.body as Record<string, unknown> | undefined)?.refresh_token;
    if (typeof token === 'string' && token) {
      await asApi((c) =>
        c.query(
          `update auth.refresh_tokens set revoked_at = now()
            where family = (select family from auth.refresh_tokens where token_hash = $1) and revoked_at is null`,
          [sha(token)],
        ),
      );
    }
    return reply.status(204).send();
  });

  app.get('/auth/user', async (req) => {
    const who = needUser(req);
    return { id: who.id, email: who.email };
  });

  // Forgot password: a link by email to a page on this server where a new password is set
  // (reset.ts). The answer is the same whether or not the email has an account, and the email goes
  // out after answering, so neither the reply nor its timing tells who uses Petlee.
  app.post('/auth/recover', async (req) => {
    const mail = email((req.body as Record<string, unknown> | undefined)?.email);
    if (!mailReady()) throw new ApiError(503, 'email_failed', 'Password reset by email is not available right now. Please try again later.');
    const sendTo = await asApi(async (c) => {
      if ((await count(c, 'reset', 'ip:' + req.ip, 60)) >= 10 || (await count(c, 'reset', mail, 60)) >= 5) throw tooManyTries();
      if ((await count(c, 'reset', mail, 1)) >= 1) throw new ApiError(429, 'over_email_send_rate_limit', 'An email was just sent. Wait a minute and try again.');
      await note(c, 'reset', 'ip:' + req.ip);
      await note(c, 'reset', mail);
      const u = (await c.query(`select id, email from auth.users where lower(email) = $1 and (banned_until is null or banned_until < now())`, [mail])).rows[0];
      if (!u) return null;
      const token = randomBytes(32).toString('base64url');
      await c.query(`delete from auth.reset_tokens where user_id = $1`, [u.id]); // only the newest link works
      await c.query(`insert into auth.reset_tokens (token_hash, user_id, expires_at) values ($1, $2, now() + interval '1 hour')`, [sha(token), u.id]);
      return { to: u.email as string, link: `${config.publicUrl}/reset-password?token=${token}` };
    });
    if (sendTo) {
      void sendMail(resetMail(sendTo.to, sendTo.link)).then((ok) => {
        if (!ok) req.log.error('reset link email failed');
      });
    }
    return { ok: true };
  });

  // Change password (the app checks the current one first by logging in). Other phones are signed out.
  app.post('/auth/password', async (req) => {
    const who = needUser(req);
    const hash = await hashPassword(password((req.body as Record<string, unknown> | undefined)?.password));
    await asApi(async (c) => {
      await c.query(`update auth.users set encrypted_password = $2, updated_at = now() where id = $1`, [who.id, hash]);
      await c.query(`update auth.refresh_tokens set revoked_at = now() where user_id = $1 and revoked_at is null and family is distinct from $2::uuid`, [who.id, who.sid ?? null]);
    });
    return { ok: true };
  });
}

/** The reset email: plain text and simple HTML (no images or trackers; one link, to our server). */
function resetMail(to: string, link: string): Mail {
  return {
    to,
    subject: 'Reset your Petlee password',
    text: `Reset your password\n\nWe received a request to reset your Petlee password. Open this link to choose a new one:\n\n${link}\n\nThe link works once, for 1 hour. If you didn't request this, you can safely ignore this email.`,
    html: `<div style="font-family:-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;color:#1f2937">
<h2 style="margin:0 0 12px">Reset your password</h2>
<p>We received a request to reset your Petlee password. Tap the button to choose a new one.</p>
<p style="margin:24px 0"><a href="${link}" style="background:#1f2937;color:#ffffff;text-decoration:none;padding:12px 22px;border-radius:10px;display:inline-block;font-weight:600">Reset password</a></p>
<p style="color:#6b7280;font-size:14px">The link works once, for 1 hour. If you didn't request this, you can safely ignore this email.</p>
</div>`,
  };
}
