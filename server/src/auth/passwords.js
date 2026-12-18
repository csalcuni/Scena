'use strict';

/**
 * Password con `scrypt` di `node:crypto`.
 *
 * Il design prevedeva argon2id, che richiede una dipendenza nativa: scrypt è
 * la scelta equivalente senza dipendenze, ed è accettabile perché il parametro
 * di costo (N = 2^14, r = 8, p = 1) rende il brute force costoso.
 *
 * Formato salvato: `scrypt$N$r$p$salt$hash` (salt e hash in base64url).
 */

const crypto = require('node:crypto');
const { promisify } = require('node:util');

const scrypt = promisify(crypto.scrypt);

const N = 16_384;
const R = 8;
const P = 1;
const KEY_LENGTH = 64;
const SALT_BYTES = 16;
const MAX_MEMORY = 128 * N * R * 2;
const MIN_PASSWORD_LENGTH = 8;

async function hashPassword(password) {
  assertPassword(password);
  return hashSecret(password);
}

/**
 * Hash di un segreto di bassa entropia come il codice OTP a 6 cifre: stesso
 * scrypt delle password (un hash veloce sarebbe forzabile in un attimo), ma
 * senza il minimo di lunghezza pensato per le password.
 */
async function hashOtp(code) {
  if (typeof code !== 'string' || code.length === 0) {
    const error = new Error('Codice OTP non valido.');
    error.code = 'invalid_otp';
    throw error;
  }
  return hashSecret(code);
}

/** `true` solo se il codice corrisponde all'hash salvato. */
function verifyOtp(code, stored) {
  return verifyPassword(code, stored);
}

async function hashSecret(value) {
  const salt = crypto.randomBytes(SALT_BYTES);
  const derived = await scrypt(value, salt, KEY_LENGTH, {
    N,
    r: R,
    p: P,
    maxmem: MAX_MEMORY,
  });
  return [
    'scrypt',
    N,
    R,
    P,
    salt.toString('base64url'),
    derived.toString('base64url'),
  ].join('$');
}

/** `true` solo se la password corrisponde. Un record malformato è `false`. */
async function verifyPassword(password, stored) {
  if (typeof password !== 'string' || typeof stored !== 'string') return false;

  const parts = stored.split('$');
  if (parts.length !== 6 || parts[0] !== 'scrypt') return false;

  const [, rawN, rawR, rawP, rawSalt, rawHash] = parts;
  const cost = {
    N: Number.parseInt(rawN, 10),
    r: Number.parseInt(rawR, 10),
    p: Number.parseInt(rawP, 10),
  };
  if (!Number.isFinite(cost.N) || !Number.isFinite(cost.r) || !Number.isFinite(cost.p)) {
    return false;
  }

  let salt;
  let expected;
  try {
    salt = Buffer.from(rawSalt, 'base64url');
    expected = Buffer.from(rawHash, 'base64url');
  } catch {
    return false;
  }
  if (salt.length === 0 || expected.length === 0) return false;

  let derived;
  try {
    derived = await scrypt(password, salt, expected.length, {
      ...cost,
      maxmem: Math.max(MAX_MEMORY, 128 * cost.N * cost.r * 2),
    });
  } catch {
    return false;
  }

  return derived.length === expected.length && crypto.timingSafeEqual(derived, expected);
}

function assertPassword(password) {
  if (typeof password !== 'string' || password.length < MIN_PASSWORD_LENGTH) {
    const error = new Error(
      `La password deve avere almeno ${MIN_PASSWORD_LENGTH} caratteri.`,
    );
    error.code = 'invalid_password';
    throw error;
  }
}

module.exports = {
  hashPassword,
  verifyPassword,
  hashOtp,
  verifyOtp,
  assertPassword,
  MIN_PASSWORD_LENGTH,
};
