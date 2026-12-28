// One error shape for the app: { "error": { "code": "...", "message": "..." } } with an HTTP status.
import type { FastifyError, FastifyReply, FastifyRequest } from 'fastify';

export class ApiError extends Error {
  status: number;
  code: string;
  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export const bad = (message: string, code = 'bad_request') => new ApiError(400, code, message);

type PgError = Error & { code?: string; severity?: string };

// Postgres error codes -> what the app is told. Messages from the database's own checks
// ("Too many invites today", "Please sign in first") are written for people and passed on.
function fromPg(e: PgError): ApiError | null {
  switch (e.code) {
    case 'P0001': return new ApiError(400, 'P0001', e.message);             // raise exception in a function
    case '42501': return new ApiError(403, '42501', 'Not allowed.');         // a security rule said no
    case '23505': return new ApiError(409, '23505', 'That already exists.');
    case '23503': return new ApiError(400, '23503', 'That refers to something that does not exist.');
    case '23514': case '23502': case '22001': case '22P02': case '22007': case '22023':
      return new ApiError(400, e.code, 'Some of the details are not valid.');
    case '57014': return new ApiError(503, '57014', 'That took too long. Please try again.');
    case '42883': case '42P01': case '42703': return new ApiError(400, e.code, 'Unknown request.');
    default: return null;
  }
}

export function onError(err: FastifyError | Error, req: FastifyRequest, reply: FastifyReply) {
  let e: ApiError | null = err instanceof ApiError ? err : fromPg(err as PgError);
  if (!e) {
    const fe = err as FastifyError;
    if (fe.validation || fe.statusCode === 400 || fe.statusCode === 413 || fe.statusCode === 415) {
      e = new ApiError(fe.statusCode ?? 400, 'bad_request', fe.statusCode === 413 ? 'That is too big.' : 'Bad request.');
    } else {
      req.log.error({ err }, 'unexpected error');
      e = new ApiError(500, 'server_error', 'Something went wrong. Please try again.');
    }
  }
  reply.status(e.status).send({ error: { code: e.code, message: e.message } });
}
