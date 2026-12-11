'use strict';

/**
 * Piccole utilità HTTP: CORS, JSON in uscita, body JSON in entrata.
 */

const { AppError, badRequest } = require('../errors');
const { config } = require('../config');

const MAX_BODY_BYTES = 64 * 1024;

function applyCors(request, response) {
  const origin = request.headers.origin;
  response.setHeader('Vary', 'Origin');
  if (!origin) return;

  const allowed = config.allowedOrigins.includes('*')
    ? '*'
    : config.allowedOrigins.includes(origin)
      ? origin
      : null;
  if (!allowed) return;

  response.setHeader('Access-Control-Allow-Origin', allowed);
  response.setHeader('Access-Control-Allow-Methods', 'GET, POST, PATCH, PUT, DELETE, OPTIONS');
  response.setHeader('Access-Control-Allow-Headers', 'Accept, Authorization, Content-Type');
  response.setHeader('Access-Control-Max-Age', '600');
}

function sendJson(response, status, payload, extraHeaders = {}) {
  const body = JSON.stringify(payload);
  response.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
    ...extraHeaders,
  });
  response.end(body);
}

function sendNoContent(response, extraHeaders = {}) {
  response.writeHead(204, extraHeaders);
  response.end();
}

/** Legge il body JSON. Un body vuoto è un oggetto vuoto. */
async function readJson(request) {
  const chunks = [];
  let size = 0;

  for await (const chunk of request) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) {
      throw new AppError(413, 'Body della richiesta troppo grande.', {
        code: 'payload_too_large',
      });
    }
    chunks.push(chunk);
  }

  if (size === 0) return {};

  const raw = Buffer.concat(chunks).toString('utf8');
  let decoded;
  try {
    decoded = JSON.parse(raw);
  } catch {
    throw badRequest('Il body deve essere JSON valido.');
  }
  if (decoded === null || typeof decoded !== 'object' || Array.isArray(decoded)) {
    throw badRequest('Il body deve essere un oggetto JSON.');
  }
  return decoded;
}

/** Estrae il token dal header `Authorization: Bearer ...`. */
function bearerToken(request) {
  const header = request.headers.authorization;
  if (typeof header !== 'string') return '';
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  return match ? match[1].trim() : '';
}

module.exports = { applyCors, sendJson, sendNoContent, readJson, bearerToken };
