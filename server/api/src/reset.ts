// The page behind the emailed reset link: /reset-password?token=... shows a form for a new password,
// posting it sets the password (once, within the hour), ends every session and says to log in in
// the app. Plain HTML, no scripts, nothing loaded from elsewhere; the link is never logged.
import type { FastifyInstance, FastifyReply } from 'fastify';
import { asApi } from './db.ts';
import { hashPassword, password, sha } from './auth.ts';

const esc = (s: string) => s.replace(/[&<>"']/g, (ch) => `&#${ch.charCodeAt(0)};`);

function page(reply: FastifyReply, title: string, body: string, status = 200) {
  return reply
    .status(status)
    .headers({
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
      'referrer-policy': 'no-referrer',
      'cache-control': 'no-store',
      'x-frame-options': 'DENY',
    })
    .send(`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><title>${esc(title)} · Petlee</title>
<style>
  body{margin:0;font-family:-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;background:#f6f4ef;color:#1f2937}
  main{max-width:420px;margin:0 auto;padding:40px 20px}
  .card{background:#fff;border-radius:18px;padding:24px;box-shadow:0 1px 3px rgba(0,0,0,.08)}
  h1{font-size:22px;margin:0 0 8px} p{line-height:1.5;color:#4b5563}
  label{display:block;font-weight:600;margin:16px 0 6px} input{width:100%;box-sizing:border-box;font-size:16px;padding:12px;border:1px solid #d1d5db;border-radius:10px}
  button{margin-top:20px;width:100%;font-size:16px;font-weight:600;padding:13px;border:0;border-radius:12px;background:#1f2937;color:#fff}
  .err{color:#b42318;font-weight:600} .brand{font-weight:800;font-size:18px;margin-bottom:16px}
</style></head>
<body><main><div class="brand">Petlee</div><div class="card">${body}</div></main></body></html>`);
}

const expired = (reply: FastifyReply) =>
  page(reply, 'Link expired', `<h1>This link has expired</h1><p>Reset links work once, for 1 hour. Open Petlee, tap <b>Forgot password</b> and ask for a new one.</p>`, 410);

function form(reply: FastifyReply, token: string, email: string, error?: string) {
  return page(
    reply,
    'Choose a new password',
    `<h1>Choose a new password</h1><p>For the Petlee account <b>${esc(email)}</b>.</p>
${error ? `<p class="err">${esc(error)}</p>` : ''}
<form method="post" action="/reset-password">
<input type="hidden" name="token" value="${esc(token)}">
<label for="p1">New password</label><input id="p1" name="password" type="password" autocomplete="new-password" minlength="8" maxlength="72" required>
<label for="p2">Type it again</label><input id="p2" name="confirm" type="password" autocomplete="new-password" minlength="8" maxlength="72" required>
<button type="submit">Set new password</button>
</form>`,
    error ? 400 : 200,
  );
}

/** The account a still-valid link belongs to, or null. */
async function linkOwner(token: string): Promise<string | null> {
  if (!/^[A-Za-z0-9_-]{43}$/.test(token)) return null;
  const r = await asApi((c) =>
    c.query(
      `select u.email from auth.reset_tokens t join auth.users u on u.id = t.user_id
        where t.token_hash = $1 and t.used_at is null and t.expires_at > now()`,
      [sha(token)],
    ),
  );
  return r.rows[0]?.email ?? null;
}

export function resetRoutes(app: FastifyInstance) {
  app.register(async (r) => {
    r.addContentTypeParser('application/x-www-form-urlencoded', { parseAs: 'string', bodyLimit: 4096 }, (_req, body, done) =>
      done(null, Object.fromEntries(new URLSearchParams(body as string))),
    );

    // logLevel silent: the token in the address must not end up in the logs
    r.get('/reset-password', { logLevel: 'silent' }, async (req, reply) => {
      const token = String((req.query as Record<string, unknown> | undefined)?.token ?? '');
      const email = await linkOwner(token);
      return email ? form(reply, token, email) : expired(reply);
    });

    r.post('/reset-password', { logLevel: 'silent' }, async (req, reply) => {
      const b = (req.body ?? {}) as Record<string, unknown>;
      const token = String(b.token ?? '');
      const email = await linkOwner(token);
      if (!email) return expired(reply);
      if (b.password !== b.confirm) return form(reply, token, email, 'The two passwords are not the same.');
      let pass: string;
      try {
        pass = password(b.password);
      } catch (e) {
        return form(reply, token, email, (e as Error).message);
      }
      const hash = await hashPassword(pass);
      const done = await asApi(async (c) => {
        const t = await c.query(
          `update auth.reset_tokens set used_at = now() where token_hash = $1 and used_at is null and expires_at > now() returning user_id`,
          [sha(token)],
        );
        if (!t.rowCount) return false; // used a moment ago (sent twice)
        const id = t.rows[0].user_id;
        await c.query(`update auth.users set encrypted_password = $2, email_confirmed_at = coalesce(email_confirmed_at, now()), updated_at = now() where id = $1`, [id, hash]);
        await c.query(`update auth.refresh_tokens set revoked_at = now() where user_id = $1 and revoked_at is null`, [id]);
        return true;
      });
      if (!done) return expired(reply);
      return page(reply, 'Password changed', `<h1>Password changed</h1><p>Open Petlee and log in with <b>${esc(email)}</b> and your new password. You've been logged out on your other phones.</p>`);
    });
  });
}
