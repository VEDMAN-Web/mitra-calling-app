// Transactional email through Brevo (formerly Sendinblue).
//
// Required env: BREVO_API_KEY, BREVO_SENDER_EMAIL, BREVO_SENDER_NAME.

const BREVO_URL = "https://api.brevo.com/v3/smtp/email";
const EMAIL_TIMEOUT_MS = 10000;

export function emailConfigured(): boolean {
  return Boolean(process.env.BREVO_API_KEY && process.env.BREVO_SENDER_EMAIL);
}

export async function sendEmail(to: string, subject: string, htmlContent: string): Promise<void> {
  if (!emailConfigured()) {
    console.error("Brevo: not configured, skipping email send");
    return;
  }

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), EMAIL_TIMEOUT_MS);
  try {
    const response = await fetch(BREVO_URL, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        accept: "application/json",
        "api-key": process.env.BREVO_API_KEY!,
      },
      body: JSON.stringify({
        sender: { name: process.env.BREVO_SENDER_NAME || "Mitra", email: process.env.BREVO_SENDER_EMAIL },
        to: [{ email: to }],
        subject,
        htmlContent,
      }),
      signal: controller.signal,
    });
    if (!response.ok) {
      console.error(`Brevo: email send failed with status ${response.status}`);
    }
  } catch (err) {
    console.error("Brevo: email request failed", (err as Error).message);
  } finally {
    clearTimeout(timer);
  }
}
