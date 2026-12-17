import { GIFTS, PARTNER_INR_PER_GIFT_DIAMOND } from "../../config/gifts";

// Old bonus records (before amountInr existed) were made when the partner got 50% of the gift value,
// so one bonus diamond stood for 2 gift diamonds.
const LEGACY_GIFT_VALUE_PER_BONUS_DIAMOND = 2;

export function roundInr(value: number): number {
  return Math.round(value * 100) / 100;
}

export function inrForGiftDiamonds(giftDiamonds: number, inrPerDiamond = PARTNER_INR_PER_GIFT_DIAMOND): number {
  return roundInr(giftDiamonds * inrPerDiamond);
}

// Rupees for one bonus record. Old records have no amountInr, so it is derived from the bonus diamonds.
export function bonusInrOf(tx: { amountInr?: number | null; amountDiamonds?: number }): number {
  return tx.amountInr ?? inrForGiftDiamonds((tx.amountDiamonds ?? 0) * LEGACY_GIFT_VALUE_PER_BONUS_DIAMOND);
}

// Same rule as bonusInrOf, for use inside MongoDB aggregations.
export const BONUS_INR_EXPRESSION = {
  $ifNull: [
    "$amountInr",
    { $multiply: ["$amountDiamonds", LEGACY_GIFT_VALUE_PER_BONUS_DIAMOND * PARTNER_INR_PER_GIFT_DIAMOND] },
  ],
};

// Gift value in diamonds for one bonus record. Old records get it from the gift catalogue.
export function giftValueDiamondsOf(meta: { giftValueDiamonds?: number; giftId?: string }): number {
  return meta.giftValueDiamonds ?? GIFTS.find((g) => g.id === meta.giftId)?.diamonds ?? 0;
}
