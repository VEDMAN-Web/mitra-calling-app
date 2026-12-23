import 'diamond_balance_response.dart';

/// One hardcoded gift option selectable on Partner Profile and Chat Details.
class GiftItem {
  const GiftItem({
    required this.id,
    required this.label,
    required this.emoji,
    required this.diamonds,
  });

  final String id;
  final String label;
  final String emoji;
  final int diamonds;

  factory GiftItem.fromJson(Map<String, dynamic> json) => GiftItem(
    id: '${json['id'] ?? json['giftId'] ?? ''}',
    label: '${json['label'] ?? json['name'] ?? ''}',
    emoji: '${json['emoji'] ?? ''}',
    diamonds: _parseInt(json['diamonds']) ?? 0,
  );
}

/// The 4 fixed gifts offered by the app (no gift-list API).
const List<GiftItem> kPartnerGifts = [
  GiftItem(id: 'rose', label: 'Rose Gift', emoji: '🌹', diamonds: 100),
  GiftItem(id: 'sticker', label: 'Sticker Gift', emoji: '🎀', diamonds: 100),
  GiftItem(id: 'umbrella', label: 'Umbrella Gift', emoji: '☂️', diamonds: 200),
  GiftItem(id: 'gift_box', label: 'Gift Box', emoji: '🎁', diamonds: 400),
];

/// Response from `POST /api/discover/{partnerId}/gift` (201).
/// `partnerBonus` is intentionally never exposed to the user.
class SendGiftResponse {
  const SendGiftResponse({
    required this.diamondBalance,
    this.gift,
    this.hasDiamondBalance = true,
  });

  final int diamondBalance;
  final GiftItem? gift;

  /// False when the API response omitted the diamond balance field, so callers
  /// should refresh `GET /api/diamonds/balance` instead of overwriting with 0.
  final bool hasDiamondBalance;

  factory SendGiftResponse.fromJson(Object? json) {
    if (json is Map) {
      final rawGift = json['gift'];
      final parsedBalance = readDiamondBalance(json);
      return SendGiftResponse(
        diamondBalance: parsedBalance ?? 0,
        hasDiamondBalance: parsedBalance != null,
        gift: rawGift is Map
            ? GiftItem.fromJson(Map<String, dynamic>.from(rawGift))
            : null,
      );
    }
    return const SendGiftResponse(diamondBalance: 0, hasDiamondBalance: false);
  }
}

int? _parseInt(Object? value) => switch (value) {
  num() => value.toInt(),
  String() => int.tryParse(value),
  _ => null,
};
