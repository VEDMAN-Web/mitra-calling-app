import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/constants/app_strings.dart';
import 'profile_model.dart';

class DiamondHistorySummary {
  const DiamondHistorySummary({
    this.totalCredited = 0,
    this.totalSpent = 0,
    this.totalPurchased = 0,
    this.totalCallSpent = 0,
    this.totalGiftSpent = 0,
  });

  factory DiamondHistorySummary.fromJson(Object? json) {
    if (json is! Map) return const DiamondHistorySummary();
    return DiamondHistorySummary(
      totalCredited: _int(json['totalCredited']),
      totalSpent: _int(json['totalSpent']),
      totalPurchased: _int(json['totalPurchased']),
      totalCallSpent: _int(json['totalCallSpent']),
      totalGiftSpent: _int(json['totalGiftSpent']),
    );
  }

  final int totalCredited;
  final int totalSpent;
  final int totalPurchased;
  final int totalCallSpent;
  final int totalGiftSpent;
}

class DiamondTransaction {
  const DiamondTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.direction,
    required this.balanceAfter,
    required this.label,
    this.createdAt,
    this.partner,
    this.callDurationSeconds,
    this.giftLabel,
    this.giftEmoji,
    this.giftImageUrl,
  });

  factory DiamondTransaction.fromJson(Map<String, dynamic> json) {
    final rawPartner = json['partner'];
    final partner = rawPartner is Map
        ? ProfileModel.fromJson(Map<String, dynamic>.from(rawPartner))
        : null;

    final call = json['call'];
    final c = call is Map ? call : null;
    final rawDur = c?['durationSeconds'];
    final duration = rawDur is num ? rawDur.toInt() : int.tryParse('$rawDur');

    final gift = json['gift'];
    final g = gift is Map ? gift : null;
    final giftLabel = g?['label']?.toString().trim();
    final giftEmoji = g?['emoji']?.toString().trim();
    final rawGiftImg = g?['imageUrl']?.toString().trim() ?? '';
    final giftImageUrl = rawGiftImg.isNotEmpty
        ? ApiConfig.resolveUrl(rawGiftImg)
        : null;

    return DiamondTransaction(
      id: '${json['id'] ?? json['_id'] ?? ''}',
      type: '${json['type'] ?? ''}'.trim(),
      amount: _int(json['amount']),
      direction: '${json['direction'] ?? ''}'.trim().toLowerCase(),
      balanceAfter: _int(json['balanceAfter']),
      label: '${json['label'] ?? ''}'.trim(),
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}')?.toLocal(),
      partner: partner,
      callDurationSeconds: duration,
      giftLabel: (giftLabel != null && giftLabel.isNotEmpty) ? giftLabel : null,
      giftEmoji: (giftEmoji != null && giftEmoji.isNotEmpty) ? giftEmoji : null,
      giftImageUrl: giftImageUrl,
    );
  }

  final String id;
  final String type;
  final int amount;
  final String direction;
  final int balanceAfter;
  final String label;
  final DateTime? createdAt;
  final ProfileModel? partner;
  final int? callDurationSeconds;
  final String? giftLabel;
  final String? giftEmoji;
  final String? giftImageUrl;

  String? get partnerAvatarUrl => partner?.avatarImageUrl;

  bool get isCredit => direction == 'credit' || amount > 0;

  DiamondTransaction copyWith({ProfileModel? partner}) => DiamondTransaction(
    id: id,
    type: type,
    amount: amount,
    direction: direction,
    balanceAfter: balanceAfter,
    label: label,
    createdAt: createdAt,
    partner: partner ?? this.partner,
    callDurationSeconds: callDurationSeconds,
    giftLabel: giftLabel,
    giftEmoji: giftEmoji,
    giftImageUrl: giftImageUrl,
  );
}

class DiamondHistoryResponse {
  const DiamondHistoryResponse({
    required this.diamondBalance,
    required this.page,
    required this.limit,
    required this.total,
    required this.hasMore,
    required this.summary,
    required this.transactions,
  });

  factory DiamondHistoryResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final rawList = json['transactions'];
    final list = <DiamondTransaction>[
      if (rawList is List)
        for (final item in rawList)
          if (item is Map)
            DiamondTransaction.fromJson(Map<String, dynamic>.from(item)),
    ];
    return DiamondHistoryResponse(
      diamondBalance: _int(json['diamondBalance']),
      page: _int(json['page'], fallback: 1),
      limit: _int(json['limit'], fallback: 20),
      total: _int(json['total']),
      hasMore: json['hasMore'] == true,
      summary: DiamondHistorySummary.fromJson(json['summary']),
      transactions: list,
    );
  }

  final int diamondBalance;
  final int page;
  final int limit;
  final int total;
  final bool hasMore;
  final DiamondHistorySummary summary;
  final List<DiamondTransaction> transactions;
}

int _int(Object? value, {int fallback = 0}) => switch (value) {
  num() => value.toInt(),
  String() => int.tryParse(value) ?? fallback,
  _ => fallback,
};
