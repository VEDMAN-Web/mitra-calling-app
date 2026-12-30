import { Request, Response } from "express";
import { Types } from "mongoose";
import { User } from "../../models/User";
import { Transaction } from "../../models/Transaction";
import { DiamondPackage } from "../../models/DiamondPackage";
import { HttpError } from "../../common/utils/HttpError";
import { googlePlayBillingEnabled } from "../../common/utils/googlePlay";
import { getUserWalletHistory } from "../../shared/services/userWalletHistory.service";

export async function getBalance(req: Request, res: Response) {
  const user = await User.findById(req.userId).select("diamondBalance");
  if (!user) throw new HttpError(404, "User not found");
  res.json({ diamondBalance: user.diamondBalance });
}

export async function listPackages(_req: Request, res: Response) {
  const packages = await DiamondPackage.find().sort({ createdAt: 1 });
  res.json({ packages, googlePlayBilling: googlePlayBillingEnabled() });
}

export async function purchasePackage(req: Request, res: Response) {
  // Gives diamonds without a payment, so it is off now that paid purchases are live.
  // FREE_DIAMONDS_ENABLED=true turns it on for a test server.
  if (process.env.FREE_DIAMONDS_ENABLED !== "true") {
    throw new HttpError(403, "Free diamonds are no longer available. Please buy a package.");
  }
  const { packageId } = req.body as { packageId?: string };
  if (!packageId || !Types.ObjectId.isValid(packageId)) throw new HttpError(400, "Invalid packageId");

  const pack = await DiamondPackage.findById(packageId);
  if (!pack) throw new HttpError(400, "Invalid packageId");

  // Demo purchase only: no real payment is processed.
  const user = await User.findByIdAndUpdate(
    req.userId,
    { $inc: { diamondBalance: pack.diamonds } },
    { new: true }
  );
  if (!user) throw new HttpError(404, "User not found");

  await Transaction.create({
    userId: user._id,
    type: "purchase",
    amount: pack.diamonds,
    balanceAfter: user.diamondBalance,
    meta: { packageId: pack.id, priceInr: pack.priceInr },
  });

  res.status(201).json({ diamondBalance: user.diamondBalance, purchased: pack });
}

export async function listTransactions(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);
  const type = typeof req.query.type === "string" ? req.query.type : undefined;

  const history = await getUserWalletHistory(req.userId!, { page, limit, type });
  res.json(history);
}
