// Minimal Razorpay REST client.
//
// Required env: RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET.
// Requests are forced over IPv4: the live key only accepts calls from the server's
// whitelisted IPv4 address, and this server otherwise prefers IPv6.
import https from "https";
import crypto from "crypto";

export type RazorpayOrder = { id: string; amount: number; currency: string; status: string };
export type RazorpayPayment = {
  id: string;
  order_id: string;
  amount: number;
  currency: string;
  status: string;
};
export type RazorpayContact = { id: string; name: string; type?: string; reference_id?: string };
export type RazorpayFundAccount = { id: string; contact_id: string; account_type: "vpa" | "bank_account" };
export type RazorpayPayout = {
  id: string;
  amount: number;
  currency: string;
  status: string;
  utr?: string | null;
  reference_id?: string | null;
  failure_reason?: string | null;
};

// Read-only shapes used by the admin Razorpay screen. Only the fields we show are listed.
export type RazorpayPaymentDetail = {
  id: string;
  order_id: string | null;
  amount: number;
  currency: string;
  status: "created" | "authorized" | "captured" | "refunded" | "failed" | string;
  method?: string;
  amount_refunded?: number;
  refund_status?: string | null;
  fee?: number | null;
  tax?: number | null;
  email?: string;
  contact?: string;
  vpa?: string | null;
  card?: { last4?: string; network?: string } | null;
  bank?: string | null;
  wallet?: string | null;
  error_code?: string | null;
  error_description?: string | null;
  created_at: number;
};
export type RazorpaySettlement = {
  id: string;
  amount: number;
  fees: number;
  tax: number;
  status: string;
  utr?: string | null;
  created_at: number;
};
// One line of Razorpay's settlement reconciliation report. Amounts are in paise.
// credit/debit are what actually moved to/from the bank (credit is after fees).
export type RazorpayReconRow = {
  type: string;
  entity_id?: string | null;
  payment_id?: string | null;
  order_id?: string | null;
  amount?: number;
  fee?: number;
  tax?: number;
  credit?: number;
  debit?: number;
  settlement_id?: string | null;
  settlement_utr?: string | null;
  settled_at?: number | null;
};
type RazorpayList<T> = { entity: "collection"; count: number; items: T[] };

// "test" or "live", read from the key prefix. null when no key is set.
export function razorpayMode(): "test" | "live" | null {
  const keyId = process.env.RAZORPAY_KEY_ID || "";
  if (keyId.startsWith("rzp_test_")) return "test";
  if (keyId.startsWith("rzp_live_")) return "live";
  return null;
}

function qs(params: Record<string, string | number | undefined>): string {
  const parts = Object.entries(params)
    .filter(([, v]) => v !== undefined && v !== "")
    .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`);
  return parts.length ? `?${parts.join("&")}` : "";
}

// from/to are unix seconds. count max is 100.
export function listPayments(params: { from?: number; to?: number; count?: number; skip?: number }) {
  return request<RazorpayList<RazorpayPaymentDetail>>("GET", `/payments${qs(params)}`);
}

export function listSettlements(params: { from?: number; to?: number; count?: number; skip?: number }) {
  return request<RazorpayList<RazorpaySettlement>>("GET", `/settlements${qs(params)}`);
}

// Every payment/refund line settled in one month, with the settlement it belongs to. count max is 1000.
export function listReconCombined(params: { year: number; month: number; count?: number; skip?: number }) {
  return request<RazorpayList<RazorpayReconRow>>("GET", `/settlements/recon/combined${qs(params)}`);
}

// RazorpayX balance of the account named in RAZORPAYX_ACCOUNT_NUMBER, in paise.
export function fetchRazorpayXBalance(accountNumber: string) {
  return request<{ balance: number; currency?: string }>("GET", `/banking_balances/${encodeURIComponent(accountNumber)}`);
}

export function razorpayConfigured(): boolean {
  return Boolean(process.env.RAZORPAY_KEY_ID && process.env.RAZORPAY_KEY_SECRET);
}

export function razorpayXConfigured(): boolean {
  return Boolean(
    process.env.RAZORPAY_KEY_ID && process.env.RAZORPAY_KEY_SECRET && process.env.RAZORPAYX_ACCOUNT_NUMBER
  );
}

function request<T>(
  method: "GET" | "POST",
  path: string,
  body?: unknown,
  extraHeaders: Record<string, string> = {}
): Promise<T> {
  const payload = body === undefined ? undefined : JSON.stringify(body);
  const auth = Buffer.from(`${process.env.RAZORPAY_KEY_ID}:${process.env.RAZORPAY_KEY_SECRET}`).toString("base64");

  return new Promise<T>((resolve, reject) => {
    const req = https.request(
      {
        hostname: "api.razorpay.com",
        path: `/v1${path}`,
        method,
        family: 4,
        timeout: 15000,
        headers: {
          authorization: `Basic ${auth}`,
          accept: "application/json",
          ...extraHeaders,
          ...(payload ? { "content-type": "application/json", "content-length": Buffer.byteLength(payload) } : {}),
        },
      },
      (res) => {
        let data = "";
        res.on("data", (chunk) => (data += chunk));
        res.on("end", () => {
          if (res.statusCode && res.statusCode >= 200 && res.statusCode < 300) {
            try {
              resolve(JSON.parse(data) as T);
            } catch {
              reject(new Error("Razorpay: invalid JSON response"));
            }
          } else {
            let reason = `status ${res.statusCode}`;
            try {
              const parsed = JSON.parse(data) as { error?: { description?: string } };
              if (parsed?.error?.description) reason = `${reason} - ${parsed.error.description}`;
            } catch {
              // ignore non-JSON error body
            }
            reject(new Error(`Razorpay: ${method} ${path} failed with ${reason}`));
          }
        });
      }
    );
    req.on("timeout", () => req.destroy(new Error("Razorpay: request timed out")));
    req.on("error", reject);
    if (payload) req.write(payload);
    req.end();
  });
}

export function createOrder(amountPaise: number, receipt: string, notes: Record<string, string>) {
  return request<RazorpayOrder>("POST", "/orders", { amount: amountPaise, currency: "INR", receipt, notes });
}

export function fetchPayment(paymentId: string) {
  return request<RazorpayPayment>("GET", `/payments/${encodeURIComponent(paymentId)}`);
}

// Every payment attempt made for one order.
export function listOrderPayments(orderId: string) {
  return request<RazorpayList<RazorpayPayment>>("GET", `/orders/${encodeURIComponent(orderId)}/payments`);
}

export function capturePayment(paymentId: string, amountPaise: number) {
  return request<RazorpayPayment>("POST", `/payments/${encodeURIComponent(paymentId)}/capture`, {
    amount: amountPaise,
    currency: "INR",
  });
}

export function createContact(input: { name: string; email?: string; contact?: string; referenceId: string }) {
  return request<RazorpayContact>("POST", "/contacts", {
    name: input.name,
    ...(input.email ? { email: input.email } : {}),
    ...(input.contact ? { contact: input.contact } : {}),
    type: "vendor",
    reference_id: input.referenceId,
  });
}

export function createFundAccount(input: {
  contactId: string;
  method: "upi" | "bank";
  upiId?: string;
  accountHolder?: string;
  accountNumber?: string;
  ifsc?: string;
}) {
  if (input.method === "upi") {
    return request<RazorpayFundAccount>("POST", "/fund_accounts", {
      contact_id: input.contactId,
      account_type: "vpa",
      vpa: { address: input.upiId },
    });
  }
  return request<RazorpayFundAccount>("POST", "/fund_accounts", {
    contact_id: input.contactId,
    account_type: "bank_account",
    bank_account: {
      name: input.accountHolder,
      ifsc: input.ifsc,
      account_number: input.accountNumber,
    },
  });
}

export function createPayout(input: {
  fundAccountId: string;
  amountPaise: number;
  mode: "UPI" | "IMPS";
  referenceId: string;
  idempotencyKey: string;
  narration?: string;
}) {
  return request<RazorpayPayout>(
    "POST",
    "/payouts",
    {
      account_number: process.env.RAZORPAYX_ACCOUNT_NUMBER,
      fund_account_id: input.fundAccountId,
      amount: input.amountPaise,
      currency: "INR",
      mode: input.mode,
      purpose: "payout",
      queue_if_low_balance: true,
      reference_id: input.referenceId,
      narration: input.narration ?? "Mitra Partner Payout",
    },
    { "X-Payout-Idempotency": input.idempotencyKey }
  );
}

// Checkout signature: HMAC-SHA256 of "<order_id>|<payment_id>" with the key secret.
export function isValidCheckoutSignature(orderId: string, paymentId: string, signature: string): boolean {
  const expected = crypto
    .createHmac("sha256", process.env.RAZORPAY_KEY_SECRET || "")
    .update(`${orderId}|${paymentId}`)
    .digest("hex");
  const a = Buffer.from(expected);
  const b = Buffer.from(signature || "");
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

export function webhookConfigured(): boolean {
  return Boolean(process.env.RAZORPAY_WEBHOOK_SECRET);
}

// Webhook signature: HMAC-SHA256 of the raw request body with the webhook secret
// (set separately from the key secret, in the Razorpay dashboard's webhook settings).
export function isValidWebhookSignature(rawBody: Buffer, signature: string): boolean {
  const expected = crypto
    .createHmac("sha256", process.env.RAZORPAY_WEBHOOK_SECRET || "")
    .update(rawBody)
    .digest("hex");
  const a = Buffer.from(expected);
  const b = Buffer.from(signature || "");
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}
