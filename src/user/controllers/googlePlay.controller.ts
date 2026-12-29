import { Request, Response } from "express";
import { Types } from "mongoose";
import { User } from "../../models/User";
import { DiamondPackage } from "../../models/DiamondPackage";
import { PaymentOrder } from "../../models/PaymentOrder";
import { HttpError } from "../../common/utils/HttpError";
import {
  PlayPurchase,
  consumePlayPurchase,
  getPlayPurchase,
  googlePlayConfigured,
  playErrorStatus,
} from "../../common/utils/googlePlay";
import { creditPaidOrder } from "./razorpay.controller";

// The app sends the purchase token Google Play gave it. The purchase is checked with Google
// itself, the diamonds are added once, and only then is the purchase marked as used. Safe to
// call again for the same token, e.g. when the app closed before it got the answer.
export async function verifyGooglePlayPurchase(req: Request, res: Response) {
  if (!googlePlayConfigured()) throw new HttpError(503, "Google Play payments are not available right now");
  const { productId, purchaseToken } = req.body as { productId?: unknown; purchaseToken?: unknown };
  if (typeof productId !== "string" || typeof purchaseToken !== "string" || !productId || !purchaseToken) {
    throw new HttpError(400, "productId and purchaseToken are required");
  }

  const pack = await DiamondPackage.findOne({ id: productId });
  if (!pack) throw new HttpError(400, "Invalid productId");

  let purchase: PlayPurchase;
  try {
    purchase = await getPlayPurchase(productId, purchaseToken);
  } catch (err) {
    const status = playErrorStatus(err);
    if (status === 400 || status === 404 || status === 410) throw new HttpError(400, "Payment could not be confirmed");
    throw err;
  }
  if (purchase.purchaseState === 2) throw new HttpError(402, "Payment is not complete yet");
  if (purchase.purchaseState !== 0) throw new HttpError(400, "Payment was cancelled");

  // The diamonds belong to the account that paid, even if someone else is signed in by now.
  const buyer = purchase.obfuscatedExternalAccountId;
  const buyerId = buyer && Types.ObjectId.isValid(buyer) ? buyer : String(req.userId);
  const quantity = purchase.quantity ?? 1;

  const order = await PaymentOrder.findOneAndUpdate(
    { providerOrderId: purchaseToken },
    {
      $setOnInsert: {
        userId: new Types.ObjectId(buyerId),
        packageId: pack._id,
        diamonds: pack.diamonds * quantity,
        // Test and promo purchases bring in no money.
        amountPaise: purchase.purchaseType === undefined ? Math.round(pack.priceInr * 100) * quantity : 0,
        currency: "INR",
        provider: "google_play",
        status: "created",
      },
    },
    { new: true, upsert: true }
  );
  await creditPaidOrder(order, purchase.orderId ?? purchaseToken);
  if (purchase.consumptionState !== 1) await consumePlayPurchase(productId, purchaseToken);

  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");
  res.json({
    diamondBalance: user.diamondBalance,
    diamondsAdded: order.diamonds,
    message: `Added ${order.diamonds} diamonds to your balance`,
  });
}
