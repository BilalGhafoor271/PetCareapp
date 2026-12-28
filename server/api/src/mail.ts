// Emails (only password-reset links), sent through Resend's HTTPS API (resend.com): port 443, so
// it works although Linveo blocks the mail ports. RESEND_API_KEY is pasted on the server with
// set_secret.sh. Until a domain of ours is verified in Resend, it only delivers to the Resend
// account's own email; after that, MAIL_FROM is set to an address on that domain.
import { config } from './config.ts';

export type Mail = { to: string; subject: string; text: string; html?: string };

let sink: ((m: Mail) => void) | null = null;
/** Tests catch emails here instead of sending them. */
export function catchMail(fn: ((m: Mail) => void) | null) {
  sink = fn;
}

/** True when emails can be sent at all (a Resend key is set). */
export const mailReady = () => !!sink || !!config.resendApiKey;

/** Sends, or returns false when email is not set up or the send failed. */
export async function sendMail(m: Mail): Promise<boolean> {
  if (sink) {
    sink(m);
    return true;
  }
  if (!config.resendApiKey) return false;
  try {
    const r = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        authorization: `Bearer ${config.resendApiKey}`,
        'content-type': 'application/json',
        'user-agent': 'petlee-server',
      },
      body: JSON.stringify({ from: config.mailFrom, to: [m.to], subject: m.subject, text: m.text, html: m.html }),
      signal: AbortSignal.timeout(15_000),
    });
    if (r.ok) return true;
    // Only the status and Resend's error name: its message can contain email addresses.
    const err = (await r.json().catch(() => null)) as { name?: unknown } | null;
    console.error(`mail: Resend refused the email: ${r.status} ${typeof err?.name === 'string' ? err.name : ''}`.trim());
    return false;
  } catch (e) {
    console.error('mail: could not reach Resend:', (e as Error).name);
    return false;
  }
}
