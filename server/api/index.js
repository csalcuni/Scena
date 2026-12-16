'use strict';

/**
 * Adattatore per Vercel: espone lo stesso router di `src/app.js` come
 * funzione serverless. Il server locale (`src/index.js`) resta invariato.
 */

const { createApp } = require('../src/app');

module.exports = createApp().handler;
