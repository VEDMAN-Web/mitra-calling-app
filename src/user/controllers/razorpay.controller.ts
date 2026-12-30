import { Request, Response } from "express";
import { Types } from "mongoose";
import { User } from "../../models/User";
import { Transaction } from "../../models/Transaction";
import { DiamondPackage } from "../../models/DiamondPackage";
import { PaymentOrder, IPaymentOrder } from "../../models/PaymentOrder";
import { HttpError } from "../../common/utils/HttpError";
import {
  razorpayConfigured,
  createOrder,
  fetchPayment,
  capturePayment,
  isValidCheckoutSignature,
} from "../../common/utils/razorpay";

const MIN_AMOUNT_PAISE = 100; // Razorpay's minimum order amount is ₹1

function requireRazorpay() {
  if (!razorpayConfigured()) throw new HttpError(503, "Payments are not available right now");
}

// Step 1: the app asks for an order for a package. The price always comes from the
// server's package, never from the app.
export async function createRazorpayOrder(req: Request, res: Response) {
  requireRazorpay();
  const { packageId, playToken } = req.body as { packageId?: string; playToken?: unknown };
  if (!packageId || !Types.ObjectId.isValid(packageId)) throw new HttpError(400, "Invalid packageId");

  const pack = await DiamondPackage.findById(packageId);
  if (!pack) throw new HttpError(400, "Invalid packageId");

  const amountPaise = Math.round(pack.priceInr * 100);
  if (amountPaise < MIN_AMOUNT_PAISE) throw new HttpError(400, "This package can't be bought with Razorpay");

  const user = await User.findById(req.userId).select("email name");
  if (!user) throw new HttpError(404, "User not found");

  const paymentOrderId = new Types.ObjectId();
  const order = await createOrder(amountPaise, String(paymentOrderId), {
    userId: String(user._id),
    packageId: String(pack._id),
  });

  await PaymentOrder.create({
    _id: paymentOrderId,
    userId: user._id,
    packageId: pack._id,
    diamonds: pack.diamonds,
    amountPaise,
    currency: "INR",
    provider: "razorpay",
    providerOrderId: order.id,
    ...(typeof playToken === "string" && playToken && { playToken }),
  });

  res.status(201).json({
    keyId: process.env.RAZORPAY_KEY_ID,
    orderId: order.id,
    amount: amountPaise,
    currency: "INR",
    packageId: String(pack._id),
    diamonds: pack.diamonds,
    prefill: { email: user.email, name: user.name },
  });
}

// Credits the order's diamonds exactly once. Safe to call again for the same order:
// the second call finds it already "paid" and changes nothing. Shared with the
// Razorpay webhook handler, which is the reliable path when the app never calls /verify.
export async function creditPaidOrder(order: IPaymentOrder, paymentId: string) {
  const claimed = await PaymentOrder.findOneAndUpdate(
    { _id: order._id, status: "created" },
    { $set: { status: "paid", providerPaymentId: paymentId, paidAt: new Date() } },
    { new: true }
  );
  if (!claimed) return { credited: false };

  const user = await User.findByIdAndUpdate(order.userId, { $inc: { diamondBalance: order.diamonds } }, { new: true });
  if (!user) throw new HttpError(404, "User not found");

  await Transaction.create({
    userId: user._id,
    type: "purchase",
    amount: order.diamonds,
    balanceAfter: user.diamondBalance,
    meta: {
      provider: order.provider,
      orderId: order.providerOrderId,
      paymentId,
      packageId: String(order.packageId),
      amountPaise: order.amountPaise,
    },
  });
  return { credited: true };
}

// Step 2: after Razorpay Checkout succeeds, the app sends the three values it got back.
// The signature proves they came from Razorpay; the payment is then re-checked with
// Razorpay itself before any diamonds are added.
export async function verifyRazorpayPayment(req: Request, res: Response) {
  requireRazorpay();
  const { razorpayOrderId, razorpayPaymentId, razorpaySignature } = req.body as {
    razorpayOrderId?: string;
    razorpayPaymentId?: string;
    razorpaySignature?: string;
  };
  if (!razorpayOrderId || !razorpayPaymentId || !razorpaySignature) {
    throw new HttpError(400, "razorpayOrderId, razorpayPaymentId and razorpaySignature are required");
  }

  const order = await PaymentOrder.findOne({ providerOrderId: razorpayOrderId, userId: req.userId });
  if (!order) throw new HttpError(404, "Order not found");

  if (order.status !== "paid") {
    if (!isValidCheckoutSignature(razorpayOrderId, razorpayPaymentId, razorpaySignature)) {
      throw new HttpError(400, "Payment could not be verified");
    }

    let payment = await fetchPayment(razorpayPaymentId);
    if (payment.order_id !== razorpayOrderId || payment.amount !== order.amountPaise || payment.currency !== "INR") {
      throw new HttpError(400, "Payment does not match this order");
    }
    if (payment.status === "authorized") payment = await capturePayment(razorpayPaymentId, order.amountPaise);
    if (payment.status !== "captured") throw new HttpError(402, "Payment is not complete");

    await creditPaidOrder(order, razorpayPaymentId);
  }

  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");
  res.json({
    diamondBalance: user.diamondBalance,
    diamondsAdded: order.diamonds,
    message: `Added ${order.diamonds} diamonds to your balance`,
  });
}
