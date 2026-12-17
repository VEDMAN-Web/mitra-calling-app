// Unit checks for Razorpay checkout-signature, webhook-signature, and RazorpayX config checks. Run with: npx tsx tests/razorpay.unit.ts
import crypto from "crypto";
import assert from "assert";

process.env.RAZORPAY_KEY_ID = "rzp_test_key";
process.env.RAZORPAY_KEY_SECRET = "unit_test_secret";
process.env.RAZORPAY_WEBHOOK_SECRET = "unit_webhook_secret";
delete process.env.RAZORPAYX_ACCOUNT_NUMBER;

import { isValidCheckoutSignature, isValidWebhookSignature, razorpayXConfigured } from "../src/common/utils/razorpay";

const orderId = "order_TEST123";
const paymentId = "pay_TEST456";
const good = crypto.createHmac("sha256", "unit_test_secret").update(`${orderId}|${paymentId}`).digest("hex");

assert.equal(isValidCheckoutSignature(orderId, paymentId, good), true, "valid signature accepted");
assert.equal(isValidCheckoutSignature(orderId, "pay_OTHER", good), false, "other payment rejected");
assert.equal(isValidCheckoutSignature("order_OTHER", paymentId, good), false, "other order rejected");
assert.equal(isValidCheckoutSignature(orderId, paymentId, good.slice(0, -1) + "0"), false, "tampered signature rejected");
assert.equal(isValidCheckoutSignature(orderId, paymentId, ""), false, "empty signature rejected");

const rawWebhook = Buffer.from(JSON.stringify({ event: "payout.processed", payload: { payout: { entity: { id: "pout_123" } } } }));
const goodWebhookSig = crypto.createHmac("sha256", "unit_webhook_secret").update(rawWebhook).digest("hex");
assert.equal(isValidWebhookSignature(rawWebhook, goodWebhookSig), true, "valid webhook signature accepted");
assert.equal(isValidWebhookSignature(rawWebhook, "bad_sig"), false, "invalid webhook signature rejected");

assert.equal(razorpayXConfigured(), false, "razorpayXConfigured is false without RAZORPAYX_ACCOUNT_NUMBER");
process.env.RAZORPAYX_ACCOUNT_NUMBER = "2323230041626905";
assert.equal(razorpayXConfigured(), true, "razorpayXConfigured is true when account number is set");

console.log("razorpay.unit: all checks passed");
