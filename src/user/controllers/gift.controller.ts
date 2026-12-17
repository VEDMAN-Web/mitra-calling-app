import { Request, Response } from "express";
import mongoose, { Types } from "mongoose";
import { User } from "../../models/User";
import { Partner } from "../../models/Partner";
import { Transaction } from "../../models/Transaction";
import { PartnerTransaction } from "../../models/PartnerTransaction";
import { GIFTS, PARTNER_GIFT_SHARE } from "../../config/gifts";
import { HttpError } from "../../common/utils/HttpError";
import { emitToActor } from "../../sockets/chat.socket";
import { bonusInrOf, inrForGiftDiamonds } from "../../common/utils/giftBonus";
import { notifyPartner } from "../../shared/services/notification.service";
import { isBlocked, isBlockedByUser } from "../../shared/services/block.service";
import { getPartnerInrPerGiftDiamond } from "../../shared/services/callRate.service";
import { nextIstDayStart } from "../../common/utils/istDay";

export async function sendGift(req: Request, res: Response) {
  const partnerId = String(req.params.partnerId);
  if (!Types.ObjectId.isValid(partnerId)) throw new HttpError(400, "Invalid partner id");

  const { giftId } = req.body as { giftId?: string };
  const gift = GIFTS.find((g) => g.id === giftId);
  if (!gift) throw new HttpError(400, "Invalid giftId");

  const partner = await Partner.findById(partnerId);
  if (!partner) throw new HttpError(404, "Partner not found");
  if (await isBlocked(partnerId, req.userId!)) throw new HttpError(403, "Partner is not available");
  if (await isBlockedByUser(partnerId, req.userId!)) throw new HttpError(403, "Partner is not available");

  const partnerBonus = Math.round(gift.diamonds * PARTNER_GIFT_SHARE);
  const perGiftDiamond = await getPartnerInrPerGiftDiamond();
  const bonusInr = inrForGiftDiamonds(gift.diamonds, perGiftDiamond);

  // Deduction and both ledger lines succeed or fail together. The balance condition in the update
  // stops parallel requests from spending the same diamonds twice.
  const session = await mongoose.startSession();
  const { user, bonusTx } = await session
    .withTransaction(async () => {
      const user = await User.findOneAndUpdate(
        { _id: req.userId, diamondBalance: { $gte: gift.diamonds } },
        { $inc: { diamondBalance: -gift.diamonds } },
        { returnDocument: "after", session }
      );
      if (!user) {
        if (!(await User.exists({ _id: req.userId }).session(session))) throw new HttpError(404, "User not found");
        throw new HttpError(402, "Insufficient diamond balance");
      }

      await Transaction.create(
        [
          {
            userId: user._id,
            type: "gift_sent",
            amount: -gift.diamonds,
            balanceAfter: user.diamondBalance,
            meta: { giftId: gift.id, partnerId },
          },
        ],
        { session }
      );

      const [bonusTx] = await PartnerTransaction.create(
        [
          {
            partnerId: partner._id,
            type: "gift_bonus",
            amountDiamonds: partnerBonus,
            amountInr: bonusInr,
            amountPaise: Math.round(bonusInr * 100),
            availableAt: nextIstDayStart(),
            meta: {
              giftId: gift.id,
              userId: String(user._id),
              giftLabel: gift.label,
              giftEmoji: gift.emoji,
              giftValueDiamonds: gift.diamonds,
              userName: user.name,
            },
          },
        ],
        { session }
      );

      return { user, bonusTx };
    })
    .finally(() => session.endSession());

  emitToActor("partner", String(partner._id), "gift:received", {
    giftId: gift.id,
    label: gift.label,
    emoji: gift.emoji,
    valueDiamonds: gift.diamonds,
    bonusInr: bonusInrOf(bonusTx),
    from: { id: String(user._id), name: user.name },
    createdAt: bonusTx.createdAt,
  });

  await notifyPartner(
    String(partner._id),
    "gift_received",
    `${gift.emoji} ${gift.label} received`,
    `+₹${bonusInrOf(bonusTx)} from ${user.name}`,
    { giftId: gift.id, bonusInr: bonusInrOf(bonusTx), userId: String(user._id) }
  );

  res.status(201).json({ diamondBalance: user.diamondBalance, gift, partnerBonus });
}
