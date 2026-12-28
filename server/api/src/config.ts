// Settings, all from the environment (the server's .env; never in the repo).

function need(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`Missing setting ${name}`);
  return v;
}

export const config = {
  port: Number(process.env.PORT ?? 8080),
  /** 0.0.0.0 in Docker; 127.0.0.1 when running on a laptop. */
  host: process.env.HOST ?? '0.0.0.0',
  /** postgres://petlee_api:<password>@db:5432/petlee */
  databaseUrl: need('DATABASE_URL'),
  /** At least 32 random bytes; signs sign-in tokens. Changing it signs everyone out. */
  jwtSecret: new TextEncoder().encode(need('JWT_SECRET')),
  /** Where uploaded files are kept: <dir>/<bucket>/<path>. */
  storageDir: process.env.STORAGE_DIR ?? '/data/storage',
  openrouterKey: process.env.OPENROUTER_API_KEY ?? '',
  /** Where people open links from emails (the reset-password page), e.g. https://petlee.199-246-88-164.sslip.io */
  publicUrl: (process.env.PUBLIC_URL || 'http://localhost:8080').replace(/\/+$/, ''),
  /** Resend API key (re_...) for reset-link emails; empty = no emails. */
  resendApiKey: (process.env.RESEND_API_KEY ?? '').trim(),
  /** The sender. Resend's test sender works until a domain of ours is verified in Resend. */
  mailFrom: process.env.MAIL_FROM || 'Petlee <onboarding@resend.dev>',
  accessSeconds: 3600,
  refreshDays: 60,
  production: process.env.NODE_ENV === 'production',
};

if (config.jwtSecret.length < 32) throw new Error('JWT_SECRET must be at least 32 characters');
