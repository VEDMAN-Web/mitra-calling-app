// Unit checks for Razorpay checkout-signature verification. Run with: npx tsx tests/razorpay.unit.ts
import crypto from "crypto";
import assert from "assert";

process.env.RAZORPAY_KEY_SECRET = "unit_test_secret";
import { isValidCheckoutSignature } from "../src/common/utils/razorpay";

const orderId = "order_TEST123";
const paymentId = "pay_TEST456";
const good = crypto.createHmac("sha256", "unit_test_secret").update(`${orderId}|${paymentId}`).digest("hex");

assert.equal(isValidCheckoutSignature(orderId, paymentId, good), true, "valid signature accepted");
assert.equal(isValidCheckoutSignature(orderId, "pay_OTHER", good), false, "other payment rejected");
assert.equal(isValidCheckoutSignature("order_OTHER", paymentId, good), false, "other order rejected");
assert.equal(isValidCheckoutSignature(orderId, paymentId, good.slice(0, -1) + "0"), false, "tampered signature rejected");
assert.equal(isValidCheckoutSignature(orderId, paymentId, ""), false, "empty signature rejected");

console.log("razorpay.unit: all checks passed");
