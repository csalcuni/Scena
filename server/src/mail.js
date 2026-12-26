'use strict';

/**
 * Invio delle email transazionali.
 *
 * Con `RESEND_API_KEY` e `MAIL_FROM` configurati usa l'API HTTP di Resend
 * (`POST https://api.resend.com/emails`). Senza configurazione ripiega sul
 * log del codice OTP, comodo in sviluppo e nei test.
 *
 * Il modulo è un oggetto mutabile di proposito: i test possono sostituire
 * `sendOtpEmail` per catturare il codice, che nel database vive solo come hash.
 */

const { config, hasMailProvider } = require('./config');

const RESEND_ENDPOINT = 'https://api.resend.com/emails';
const OTP_SUBJECT = 'Il tuo codice di verifica per Scena';

async function sendOtpEmail({ email, code }) {
  if (!hasMailProvider()) {
    console.log(`[mail] codice OTP per ${email}: ${code}`);
    return;
  }

  const response = await fetch(RESEND_ENDPOINT, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${config.resendApiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      from: config.mailFrom,
      to: [email],
      subject: OTP_SUBJECT,
      text: otpText(code),
      html: otpHtml(code),
    }),
  });

  if (!response.ok) {
    const detail = await response.text().catch(() => '');
    throw new Error(
      `Invio OTP fallito (Resend ${response.status}): ${detail.slice(0, 300)}`,
    );
  }
}

function otpText(code) {
  return [
    'Ciao,',
    '',
    `il tuo codice di verifica per Scena è: ${code}`,
    '',
    'Il codice scade fra 10 minuti. Se non hai richiesto tu la registrazione, ignora questa email.',
    '',
    'Scena',
  ].join('\n');
}

function otpHtml(code) {
  return [
    '<div style="font-family: Arial, Helvetica, sans-serif; color: #1a1a1a; line-height: 1.5;">',
    '<p>Ciao,</p>',
    '<p>il tuo codice di verifica per Scena è:</p>',
    `<p style="font-size: 28px; font-weight: bold; letter-spacing: 6px; margin: 16px 0;">${escapeHtml(code)}</p>`,
    '<p>Il codice scade fra 10 minuti. Se non hai richiesto tu la registrazione, ignora questa email.</p>',
    '<p>Scena</p>',
    '</div>',
  ].join('\n');
}

function escapeHtml(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

module.exports = { sendOtpEmail };
