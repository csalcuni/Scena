'use strict';

/**
 * Invio delle email transazionali.
 *
 * Oggi non c'è un provider configurato: il codice OTP viene stampato nei log
 * del backend. Quando si aggiungerà un provider (Resend, Brevo, SMTP) basta
 * sostituire `sendOtpEmail` mantenendo la stessa firma.
 *
 * Il modulo è un oggetto mutabile di proposito: i test possono sostituire
 * `sendOtpEmail` per catturare il codice, che nel database vive solo come hash.
 */

async function sendOtpEmail({ email, code }) {
  console.log(`[mail] codice OTP per ${email}: ${code}`);
}

module.exports = { sendOtpEmail };
