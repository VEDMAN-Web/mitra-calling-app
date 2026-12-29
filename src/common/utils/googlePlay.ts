// Minimal Google Play Developer API client (diamond packs bought with Google Play).
//
// Required env: GOOGLE_PLAY_SERVICE_ACCOUNT_FILE, the path of the service account key file.
// Keep that file on the server only, outside this repository.
// GOOGLE_PLAY_BILLING_ENABLED=true then makes the app offer Google Play next to Razorpay.
import { GoogleAuth } from "google-auth-library";

const PACKAGE_NAME = "com.crushcall.realvideo.com";
const BASE = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE_NAME}`;

export type PlayPurchase = {
  orderId?: string;
  purchaseState?: number; // 0 purchased, 1 cancelled, 2 pending
  consumptionState?: number; // 0 not consumed yet, 1 consumed
  purchaseType?: number; // only set when no real money was paid: 0 test, 1 promo code, 2 rewarded
  quantity?: number;
  obfuscatedExternalAccountId?: string;
};

export type PlayRequest = <T>(method: "GET" | "POST", url: string, body?: unknown) => Promise<T>;

let auth: GoogleAuth | undefined;
const defaultRequest: PlayRequest = async <T>(method: "GET" | "POST", url: string, body?: unknown) => {
  auth ??= new GoogleAuth({
    keyFile: process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_FILE,
    scopes: ["https://www.googleapis.com/auth/androidpublisher"],
  });
  const res = await auth.request<T>({ method, url, data: body, timeout: 15000 });
  return res.data;
};

let request: PlayRequest = defaultRequest;

// Test seam: replaces the calls to Google. Call with no argument to restore the real ones.
export function setPlayRequestForTests(fn?: PlayRequest): void {
  request = fn ?? defaultRequest;
}

export function googlePlayConfigured(): boolean {
  return Boolean(process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_FILE);
}

export function googlePlayBillingEnabled(): boolean {
  return googlePlayConfigured() && process.env.GOOGLE_PLAY_BILLING_ENABLED === "true";
}

// HTTP status of a failed call to Google, if there was an answer.
export function playErrorStatus(err: unknown): number | undefined {
  return (err as { response?: { status?: number } })?.response?.status;
}

function purchaseUrl(productId: string, purchaseToken: string): string {
  return `${BASE}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}`;
}

export function getPlayPurchase(productId: string, purchaseToken: string) {
  return request<PlayPurchase>("GET", purchaseUrl(productId, purchaseToken));
}

// Marks the purchase as used, so the same pack can be bought again.
export function consumePlayPurchase(productId: string, purchaseToken: string) {
  return request<unknown>("POST", `${purchaseUrl(productId, purchaseToken)}:consume`);
}

const toPrice = (paise: number) => ({ priceMicros: String(paise * 10000), currency: "INR" });

// Tells Google about a sale paid with Razorpay. Google wants this within 24 hours.
export function reportExternalSale(sale: { id: string; token: string; amountPaise: number; paidAt: Date }) {
  // Pack prices include GST. 0 until SALES_GST_PERCENT is set.
  const gst = Number(process.env.SALES_GST_PERCENT) || 0;
  const preTax = Math.round(sale.amountPaise / (1 + gst / 100));
  return request<unknown>("POST", `${BASE}/externalTransactions?externalTransactionId=${encodeURIComponent(sale.id)}`, {
    originalPreTaxAmount: toPrice(preTax),
    originalTaxAmount: toPrice(sale.amountPaise - preTax),
    transactionTime: sale.paidAt.toISOString(),
    oneTimeTransaction: { externalTransactionToken: sale.token },
    // Google needs a state for India. Users never give theirs, so this is the seller's.
    userTaxAddress: { regionCode: "IN", administrativeArea: "GUJARAT" },
  });
}
