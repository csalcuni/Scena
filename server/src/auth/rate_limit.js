'use strict';

/**
 * Rate limit a finestra fissa, tenuto in memoria.
 *
 * Pensato per il singolo processo del backend: si azzera al riavvio e non è
 * condiviso fra istanze. Gli hash e i tentativi degli OTP restano invece nel
 * database, quindi la protezione più importante sopravvive ai riavvii.
 */

const buckets = new Map();
const MAX_BUCKETS = 1000;

/**
 * Consuma un'unità dal bucket `key`.
 *
 * @returns {{ allowed: boolean, retryAfterMs: number }}
 */
function consume(key, { limit, windowMs, now = Date.now() }) {
  const entry = buckets.get(key);

  if (!entry || now - entry.start >= windowMs) {
    if (buckets.size >= MAX_BUCKETS) prune(now);
    buckets.set(key, { start: now, count: 1 });
    return { allowed: true, retryAfterMs: 0 };
  }

  if (entry.count >= limit) {
    return { allowed: false, retryAfterMs: windowMs - (now - entry.start) };
  }

  entry.count += 1;
  return { allowed: true, retryAfterMs: 0 };
}

/** Elimina i bucket scaduti, così la mappa non cresce senza limite. */
function prune(now = Date.now()) {
  for (const [key, entry] of buckets) {
    // Le finestre in uso durano al massimo qualche ora; un margine largo basta.
    if (now - entry.start > 60 * 60 * 1000) buckets.delete(key);
  }
}

/** Solo per i test: riparte da zero. */
function reset() {
  buckets.clear();
}

module.exports = { consume, reset };
