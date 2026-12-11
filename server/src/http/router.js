'use strict';

/**
 * Router minimale: percorsi con segmenti `:param` e coda `*rest`.
 *
 * Esempi:
 *   router.add('GET', '/v1/health', handler)
 *   router.add('GET', '/v1/library/:id', handler)
 *   router.add('GET', '/v1/tmdb/*rest', handler)
 */

const { AppError } = require('../errors');

function createRouter() {
  const routes = [];

  function add(method, pattern, handler) {
    routes.push({ method: method.toUpperCase(), segments: split(pattern), handler });
    return router;
  }

  /**
   * Restituisce `{ handler, params }` oppure lancia 405 se il percorso esiste
   * ma non per quel metodo. `null` se il percorso è sconosciuto.
   */
  function match(method, pathname) {
    const parts = split(pathname);
    const allowedMethods = new Set();

    for (const route of routes) {
      const params = matchSegments(route.segments, parts);
      if (!params) continue;
      if (route.method !== method.toUpperCase()) {
        allowedMethods.add(route.method);
        continue;
      }
      return { handler: route.handler, params };
    }

    if (allowedMethods.size > 0) {
      throw new AppError(405, 'Metodo non consentito per questa rotta.', {
        code: 'method_not_allowed',
        details: { allowed: [...allowedMethods].sort() },
      });
    }
    return null;
  }

  const router = { add, match };
  return router;
}

function split(value) {
  return String(value ?? '')
    .split('?')[0]
    .split('/')
    .filter((segment) => segment.length > 0);
}

function matchSegments(pattern, parts) {
  const params = {};

  for (let index = 0; index < pattern.length; index += 1) {
    const segment = pattern[index];

    if (segment.startsWith('*')) {
      const rest = parts.slice(index).map(decodeURIComponent).join('/');
      params[segment.slice(1)] = rest;
      return params;
    }

    if (index >= parts.length) return null;

    if (segment.startsWith(':')) {
      params[segment.slice(1)] = decodeURIComponent(parts[index]);
      continue;
    }

    if (segment !== decodeURIComponent(parts[index])) return null;
  }

  return pattern.length === parts.length ? params : null;
}

module.exports = { createRouter };
