'use strict';

/**
 * Validazione dei body JSON. Ogni funzione lancia `badRequest` con il campo
 * colpevole, così il client può dire all'utente *cosa* è sbagliato.
 */

const { badRequest } = require('../errors');

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;

function fail(field, reason) {
  throw badRequest(`Campo non valido: ${field}.`, { field, reason });
}

function has(body, field) {
  return Object.prototype.hasOwnProperty.call(body, field);
}

function optionalString(body, field, { maxLength = 2000, emptyAsNull = false } = {}) {
  if (!has(body, field) || body[field] === undefined) return undefined;
  if (body[field] === null) return null;
  if (typeof body[field] !== 'string') fail(field, 'deve essere una stringa');
  const value = body[field].trim();
  if (value.length > maxLength) fail(field, `massimo ${maxLength} caratteri`);
  if (emptyAsNull && value.length === 0) return null;
  return value;
}

function requiredString(body, field, options = {}) {
  const value = optionalString(body, field, options);
  if (value === undefined || value === null || value.length === 0) {
    fail(field, 'obbligatorio');
  }
  return value;
}

function optionalInteger(body, field, { min = null, max = null } = {}) {
  if (!has(body, field) || body[field] === undefined) return undefined;
  if (body[field] === null) return null;
  if (!Number.isInteger(body[field])) fail(field, 'deve essere un intero');
  const value = body[field];
  if (min !== null && value < min) fail(field, `minimo ${min}`);
  if (max !== null && value > max) fail(field, `massimo ${max}`);
  return value;
}

function requiredInteger(body, field, options = {}) {
  const value = optionalInteger(body, field, options);
  if (value === undefined || value === null) fail(field, 'obbligatorio');
  return value;
}

function optionalBoolean(body, field) {
  if (!has(body, field) || body[field] === undefined) return undefined;
  if (typeof body[field] !== 'boolean') fail(field, 'deve essere booleano');
  return body[field];
}

function requiredBoolean(body, field) {
  const value = optionalBoolean(body, field);
  if (value === undefined) fail(field, 'obbligatorio');
  return value;
}

function oneOf(value, allowed, field) {
  if (!allowed.includes(value)) {
    fail(field, `valori ammessi: ${allowed.join(', ')}`);
  }
  return value;
}

function uuid(value, field) {
  if (typeof value !== 'string' || !UUID_PATTERN.test(value)) fail(field, 'uuid non valido');
  return value;
}

function uuidArray(value, field) {
  if (!Array.isArray(value)) fail(field, 'deve essere una lista di uuid');
  const seen = new Set();
  for (const entry of value) {
    uuid(entry, field);
    seen.add(entry.toLowerCase());
  }
  return [...seen];
}

function stringArray(value, field, { maxLength = 60, maxItems = 50 } = {}) {
  if (!Array.isArray(value)) fail(field, 'deve essere una lista di stringhe');
  if (value.length > maxItems) fail(field, `massimo ${maxItems} elementi`);
  const out = [];
  for (const entry of value) {
    if (typeof entry !== 'string') fail(field, 'deve essere una lista di stringhe');
    const trimmed = entry.trim();
    if (trimmed.length === 0) continue;
    if (trimmed.length > maxLength) fail(field, `massimo ${maxLength} caratteri per voce`);
    out.push(trimmed);
  }
  return [...new Set(out)];
}

function integerArray(value, field, { maxItems = 200 } = {}) {
  if (!Array.isArray(value)) fail(field, 'deve essere una lista di interi');
  if (value.length > maxItems) fail(field, `massimo ${maxItems} elementi`);
  return [...new Set(value.map((entry) => {
    if (!Number.isInteger(entry)) fail(field, 'deve essere una lista di interi');
    return entry;
  }))];
}

function plainObject(value, field) {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    fail(field, 'deve essere un oggetto');
  }
  return value;
}

/** Data ISO o `YYYY-MM-DD` -> 'YYYY-MM-DD'. */
function optionalDate(body, field) {
  if (!has(body, field) || body[field] === undefined || body[field] === null) return undefined;
  if (typeof body[field] !== 'string') fail(field, 'deve essere una data');
  const raw = body[field].slice(0, 10);
  if (!DATE_PATTERN.test(raw)) fail(field, 'usa il formato YYYY-MM-DD');
  const parsed = new Date(`${raw}T00:00:00Z`);
  if (Number.isNaN(parsed.getTime())) fail(field, 'data non valida');
  return raw;
}

/** Timestamp ISO -> Date. Assente/null = adesso. */
function timestampOrNow(value, field) {
  if (value === undefined || value === null) return new Date();
  if (typeof value !== 'string') fail(field, 'deve essere una data ISO-8601');
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) fail(field, 'data ISO-8601 non valida');
  return parsed;
}

module.exports = {
  has,
  optionalString,
  requiredString,
  optionalInteger,
  requiredInteger,
  optionalBoolean,
  requiredBoolean,
  oneOf,
  uuid,
  uuidArray,
  stringArray,
  integerArray,
  plainObject,
  optionalDate,
  timestampOrNow,
};
