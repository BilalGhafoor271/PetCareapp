import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import type { FastifyInstance } from 'fastify';
import { call, signUp, sql, start, stop } from './helpers.ts';

let app: FastifyInstance;
before(async () => (app = await start({ live: false })));
after(stop);

const post = (url: string, payload: unknown) => app.inject({ method: 'POST', url, payload: payload as object });

test('sign up, then log in; a second sign-up with the same email is refused', async () => {
  const s = await signUp(app, 'Sara');
  assert.ok(s.access_token && s.refresh_token);
  assert.equal(sql(`select raw_user_meta_data->>'name' from auth.users where id = '${s.user.id}'`), 'Sara');
  const again = await post('/auth/signup', { email: s.user.email.toUpperCase(), password: 'Another-pass-1' });
  assert.equal(again.statusCode, 409);
  assert.equal(again.json().error.code, 'user_already_exists');
  const ok = await post('/auth/login', { email: s.user.email, password: s.password });
  assert.equal(ok.statusCode, 200);
  assert.equal(ok.json().user.id, s.user.id);
  const me = await call(app, ok.json(), 'GET', '/auth/user');
  assert.equal(me.json().email, s.user.email);
});

test('wrong password and unknown email give invalid_credentials; weak password and bad email are refused', async () => {
  const s = await signUp(app);
  for (const body of [{ email: s.user.email, password: 'nope-nope-nope' }, { email: 'nobody.here@example.com', password: 'x' }]) {
    const r = await post('/auth/login', body);
    assert.equal(r.statusCode, 400);
    assert.equal(r.json().error.code, 'invalid_credentials');
  }
  assert.equal((await post('/auth/signup', { email: 'short.pw@example.com', password: '1234567' })).json().error.code, 'weak_password');
  assert.equal((await post('/auth/signup', { email: 'not-an-email', password: 'Secret-pass-123' })).json().error.code, 'email_address_invalid');
});

test('an account copied from Supabase (bcrypt $2a$ hash) logs in with its old password', async () => {
  const id = sql(`insert into auth.users (email, encrypted_password, email_confirmed_at)
                  values ('copied.user@example.com', extensions.crypt('Old-password-1', extensions.gen_salt('bf', 10)), now()) returning id`);
  assert.match(sql(`select encrypted_password from auth.users where id = '${id}'`), /^\$2a\$10\$/);
  const r = await post('/auth/login', { email: 'Copied.User@example.com', password: 'Old-password-1' });
  assert.equal(r.statusCode, 200);
  assert.equal(r.json().user.id, id);
});

test('username login: login_email gives the email only with the right password', async () => {
  const s = await signUp(app);
  const name = 'tester' + Date.now().toString().slice(-6);
  const set = await call(app, s, 'POST', '/rpc/set_username', { p_username: name });
  assert.equal(set.statusCode, 200, set.body);
  const good = await post('/rpc/login_email', { p_username: name, p_password: s.password });
  assert.equal(good.json().email, s.user.email);
  const badPw = await post('/rpc/login_email', { p_username: name, p_password: 'wrong-wrong' });
  assert.equal(badPw.json().error, 'wrong_password');
});

test('refresh replaces the token; reusing an old one later ends the session', async () => {
  const s = await signUp(app);
  const r1 = await post('/auth/refresh', { refresh_token: s.refresh_token });
  assert.equal(r1.statusCode, 200);
  const next = r1.json();
  assert.notEqual(next.refresh_token, s.refresh_token);
  // a quick retry of the old token is refused but harmless
  assert.equal((await post('/auth/refresh', { refresh_token: s.refresh_token })).json().error.code, 'refresh_token_already_used');
  assert.equal((await post('/auth/refresh', { refresh_token: next.refresh_token })).statusCode, 200);
  // a reuse long after (simulated): the whole session family is ended
  sql(`update auth.refresh_tokens set revoked_at = now() - interval '1 hour' where token_hash = encode(sha256('${s.refresh_token}'::bytea), 'hex')`);
  assert.equal((await post('/auth/refresh', { refresh_token: s.refresh_token })).statusCode, 401);
  assert.equal(sql(`select count(*) from auth.refresh_tokens where user_id = '${s.user.id}' and revoked_at is null`), '0');
});

test('log out ends the refresh token', async () => {
  const s = await signUp(app);
  assert.equal((await post('/auth/logout', { refresh_token: s.refresh_token })).statusCode, 204);
  assert.equal((await post('/auth/refresh', { refresh_token: s.refresh_token })).statusCode, 401);
});

const form = (url: string, fields: Record<string, string>) =>
  app.inject({ method: 'POST', url, headers: { 'content-type': 'application/x-www-form-urlencoded' }, payload: new URLSearchParams(fields).toString() });

test('forgot password: the emailed link opens a page that sets a new password, once', async () => {
  const { catchMail } = await import('../src/mail.ts');
  const s = await signUp(app);
  const mails: { to: string; text: string; html?: string }[] = [];
  catchMail((m) => mails.push(m));
  try {
    assert.equal((await post('/auth/recover', { email: s.user.email.toUpperCase() })).statusCode, 200);
    assert.equal(mails.length, 1);
    assert.equal(mails[0].to, s.user.email);
    const link = mails[0].text.match(/(\S+\/reset-password\?token=([A-Za-z0-9_-]{43}))/)!;
    assert.ok(mails[0].html?.includes(link[1]), 'the button has the same link');
    const token = link[2];
    assert.notEqual(sql(`select token_hash from auth.reset_tokens where user_id = '${s.user.id}'`), token, 'only a hash is kept');

    const open = await app.inject({ method: 'GET', url: `/reset-password?token=${token}` });
    assert.equal(open.statusCode, 200);
    assert.match(open.body, /Choose a new password/);
    assert.ok(open.body.includes(s.user.email));
    assert.match(String(open.headers['content-security-policy']), /default-src 'none'/);
    assert.equal(open.headers['cache-control'], 'no-store');
    assert.equal(open.headers['referrer-policy'], 'no-referrer');
    assert.equal((await app.inject({ method: 'GET', url: '/reset-password?token=' + 'x'.repeat(43) })).statusCode, 410, 'unknown link');

    const differ = await form('/reset-password', { token, password: 'New-password-9', confirm: 'New-password-8' });
    assert.match(differ.body, /not the same/);
    assert.match((await form('/reset-password', { token, password: 'short', confirm: 'short' })).body, /at least 8 characters/);
    const done = await form('/reset-password', { token, password: 'New-password-9', confirm: 'New-password-9' });
    assert.equal(done.statusCode, 200);
    assert.match(done.body, /Password changed/);
    assert.equal((await post('/auth/login', { email: s.user.email, password: 'New-password-9' })).statusCode, 200);
    assert.equal((await post('/auth/refresh', { refresh_token: s.refresh_token })).statusCode, 401, 'old sessions end');
    assert.equal((await form('/reset-password', { token, password: 'Another-pass-9', confirm: 'Another-pass-9' })).statusCode, 410, 'a link works once');
    assert.equal((await app.inject({ method: 'GET', url: `/reset-password?token=${token}` })).statusCode, 410);

    // a newer link replaces the older one; an expired one doesn't open
    sql(`update auth.attempts set at = at - interval '2 minutes'`);
    await post('/auth/recover', { email: s.user.email });
    sql(`update auth.attempts set at = at - interval '2 minutes'`);
    await post('/auth/recover', { email: s.user.email });
    const [older, newer] = mails.slice(1).map((m) => m.text.match(/token=([A-Za-z0-9_-]{43})/)![1]);
    assert.equal((await app.inject({ method: 'GET', url: `/reset-password?token=${older}` })).statusCode, 410);
    assert.equal((await app.inject({ method: 'GET', url: `/reset-password?token=${newer}` })).statusCode, 200);
    sql(`update auth.reset_tokens set expires_at = now() - interval '1 second'`);
    assert.equal((await app.inject({ method: 'GET', url: `/reset-password?token=${newer}` })).statusCode, 410);
  } finally {
    catchMail(null);
  }
});

test('forgot password: answers never tell whether an email has an account', async () => {
  const { catchMail } = await import('../src/mail.ts');
  const s = await signUp(app);
  const stranger = `pawpilot.aitest.none.${Date.now()}@example.com`;
  const mails: unknown[] = [];
  catchMail((m) => mails.push(m));
  try {
    const answers = async (mail: string) => {
      const a = await post('/auth/recover', { email: mail });
      const b = await post('/auth/recover', { email: mail }); // again within a minute
      return [a.statusCode, a.body, b.statusCode, b.json().error?.code];
    };
    assert.deepEqual(await answers(s.user.email), await answers(stranger));
    assert.equal(mails.length, 1, 'only the real account got an email');
  } finally {
    catchMail(null);
  }
  // with no mail account set up, everyone hears it's not available
  assert.equal((await post('/auth/recover', { email: stranger })).json().error.code, 'email_failed');
});

test('forgot password: the email goes to Resend with the key; a refused send never shows', async () => {
  const { config } = await import('../src/config.ts');
  const realFetch = globalThis.fetch;
  const realError = console.error;
  const sent: { url: string; headers: Headers; body: any }[] = [];
  const logged: string[] = [];
  let refuse = false;
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input instanceof Request ? input.url : input);
    if (!url.startsWith('https://api.resend.com/')) return realFetch(input, init);
    sent.push({ url, headers: new Headers(init?.headers), body: JSON.parse(String(init?.body)) });
    return refuse
      ? Response.json({ statusCode: 403, name: 'validation_error', message: 'You can only send testing emails to your own email address (owner@example.com).' }, { status: 403 })
      : Response.json({ id: '49a3999c-0ce1-4ea6-ab68-afcd6dc2e794' });
  }) as typeof fetch;
  console.error = (...a: unknown[]) => void logged.push(a.join(' '));
  config.resendApiKey = 're_test_key';
  const arrived = async (n: number) => {
    for (let i = 0; i < 100 && sent.length < n; i++) await new Promise((r) => setTimeout(r, 10));
    await new Promise((r) => setTimeout(r, 20)); // let a refused send finish logging
  };
  try {
    const s = await signUp(app);
    assert.equal((await post('/auth/recover', { email: s.user.email })).statusCode, 200);
    await arrived(1);
    assert.equal(sent.length, 1);
    const [m] = sent;
    assert.equal(m.url, 'https://api.resend.com/emails');
    assert.equal(m.headers.get('authorization'), 'Bearer re_test_key');
    assert.equal(m.body.from, 'Petlee <onboarding@resend.dev>');
    assert.deepEqual(m.body.to, [s.user.email]);
    assert.equal(m.body.subject, 'Reset your Petlee password');
    const link = m.body.text.match(/\S+\/reset-password\?token=[A-Za-z0-9_-]{43}/)[0];
    assert.ok(m.body.html.includes(link));

    refuse = true;
    const other = await signUp(app);
    const r = await post('/auth/recover', { email: other.user.email });
    assert.equal(r.statusCode, 200, 'the person hears the same as always');
    await arrived(2);
    assert.equal(sent.length, 2);
    assert.deepEqual(logged, ['mail: Resend refused the email: 403 validation_error']);
    assert.ok(!logged.join().includes('@'), 'no email address in the log');
  } finally {
    globalThis.fetch = realFetch;
    console.error = realError;
    config.resendApiKey = '';
    sql(`delete from auth.attempts`); // this test's sign-ups don't count against the later tests
  }
});

test('the bare address says the server is running; unknown paths give a plain 404', async () => {
  const root = await app.inject({ method: 'GET', url: '/' });
  assert.equal(root.statusCode, 200);
  assert.equal(root.json().status, 'running');
  const none = await app.inject({ method: 'GET', url: '/no-such-page' });
  assert.equal(none.statusCode, 404);
  assert.deepEqual(none.json(), { error: { code: 'not_found', message: 'Not found.' } });
});

test('change password keeps this phone signed in and signs out the others', async () => {
  const s = await signUp(app);
  const other = (await post('/auth/login', { email: s.user.email, password: s.password })).json();
  const r = await call(app, s, 'POST', '/auth/password', { password: 'Changed-pass-1' });
  assert.equal(r.statusCode, 200);
  assert.equal((await post('/auth/refresh', { refresh_token: s.refresh_token })).statusCode, 200);
  assert.equal((await post('/auth/refresh', { refresh_token: other.refresh_token })).statusCode, 401);
  assert.equal((await post('/auth/login', { email: s.user.email, password: 'Changed-pass-1' })).statusCode, 200);
});

test('too many wrong passwords for one email are slowed down', async () => {
  const s = await signUp(app);
  let last = 0;
  for (let i = 0; i < 11; i++) last = (await post('/auth/login', { email: s.user.email, password: 'wrong-' + i })).statusCode;
  assert.equal(last, 429);
});

test('a bad or expired token is refused; delete_my_account removes the login and its data', async () => {
  assert.equal((await call(app, { access_token: 'x.y.z' } as never, 'POST', '/rpc/my_chats', {})).json().error.code, 'bad_jwt');
  const s = await signUp(app);
  await call(app, s, 'POST', '/db/insert', { table: 'user_stores', rows: { user_id: s.user.id, store_key: 'pets', data: { pets: [] } } });
  assert.equal((await call(app, s, 'POST', '/rpc/delete_my_account', {})).statusCode, 200);
  assert.equal(sql(`select count(*) from auth.users where id = '${s.user.id}'`), '0');
  assert.equal(sql(`select count(*) from public.user_stores where user_id = '${s.user.id}'`), '0');
});
