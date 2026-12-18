'use strict';

/**
 * Errori applicativi con status HTTP e codice stabile.
 *
 * Il client distingue i casi guardando `code`, non il testo italiano:
 * `invalid_credentials`, `unauthorized`, `not_found`, `validation`, ...
 */

class AppError extends Error {
  constructor(status, message, { code = 'error', details = undefined, cause } = {}) {
    super(message, cause ? { cause } : undefined);
    this.name = 'AppError';
    this.status = status;
    this.code = code;
    this.details = details;
  }

  toPayload() {
    return {
      error: this.message,
      code: this.code,
      ...(this.details ? { details: this.details } : {}),
    };
  }
}

const badRequest = (message, details) =>
  new AppError(400, message, { code: 'validation', details });

const unauthorized = (message = 'Autenticazione richiesta.') =>
  new AppError(401, message, { code: 'unauthorized' });

const invalidCredentials = () =>
  new AppError(401, 'Credenziali non valide.', { code: 'invalid_credentials' });

const forbidden = (message = 'Operazione non consentita.') =>
  new AppError(403, message, { code: 'forbidden' });

const notFound = (message = 'Risorsa non trovata.') =>
  new AppError(404, message, { code: 'not_found' });

const conflict = (message, { code = 'conflict', details } = {}) =>
  new AppError(409, message, { code, details });

const upstream = (message, details) =>
  new AppError(502, message, { code: 'upstream_unavailable', details });

const unavailable = (message) =>
  new AppError(503, message, { code: 'service_unavailable' });

const tooManyRequests = (message, { retryAfterSeconds } = {}) =>
  new AppError(429, message, {
    code: 'rate_limited',
    details: retryAfterSeconds ? { retryAfterSeconds } : undefined,
  });

module.exports = {
  AppError,
  badRequest,
  unauthorized,
  invalidCredentials,
  forbidden,
  notFound,
  conflict,
  upstream,
  unavailable,
  tooManyRequests,
};
