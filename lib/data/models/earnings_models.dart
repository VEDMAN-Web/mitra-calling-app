import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

/// Talk-time KPIs shared by the dashboard and payout summary.
mixin CallKpis {
  int get callsCompleted;
  int get totalTalkSeconds;
  int get avgCallDurationSeconds;

  int get talkMinutes => (totalTalkSeconds / 60).round();
  int get avgCallMinutes => (avgCallDurationSeconds / 60).round();
}

/// `GET /partners/dashboard`: today's numbers (money in rupees).
class DashboardSummary extends Equatable with CallKpis {
  const DashboardSummary({
    this.isOnline = false,
    this.fixedPay = 0,
    this.giftBonus = 0,
    this.totalPayout = 0,
    this.callsCompleted = 0,
    this.totalTalkSeconds = 0,
    this.avgCallDurationSeconds = 0,
    this.onlineSeconds = 0,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) =>
      DashboardSummary(
        isOnline: Json.boolean(json['isOnline']),
        fixedPay: Json.number(json['fixedPayToday']) ?? 0,
        giftBonus: Json.number(json['giftBonusToday']) ?? 0,
        totalPayout: Json.number(json['totalPayoutToday']) ?? 0,
        callsCompleted: Json.integer(json['callsCompleted']) ?? 0,
        totalTalkSeconds: Json.integer(json['totalTalkSeconds']) ?? 0,
        avgCallDurationSeconds:
            Json.integer(json['avgCallDurationSeconds']) ?? 0,
        onlineSeconds: Json.integer(json['onlineSecondsToday']) ?? 0,
      );

  final bool isOnline;
  final num fixedPay;
  final num giftBonus;
  final num totalPayout;
  @override
  final int callsCompleted;
  @override
  final int totalTalkSeconds;
  @override
  final int avgCallDurationSeconds;
  final int onlineSeconds;

  int get onlineMinutes => (onlineSeconds / 60).round();

  DashboardSummary copyWith({bool? isOnline}) => DashboardSummary(
    isOnline: isOnline ?? this.isOnline,
    fixedPay: fixedPay,
    giftBonus: giftBonus,
    totalPayout: totalPayout,
    callsCompleted: callsCompleted,
    totalTalkSeconds: totalTalkSeconds,
    avgCallDurationSeconds: avgCallDurationSeconds,
    onlineSeconds: onlineSeconds,
  );

  @override
  List<Object?> get props => [
    isOnline,
    fixedPay,
    giftBonus,
    totalPayout,
    callsCompleted,
    totalTalkSeconds,
    avgCallDurationSeconds,
    onlineSeconds,
  ];
}

/// `GET /partners/payout`: one day's payout plus the wallet balance.
class PayoutSummary extends Equatable with CallKpis {
  const PayoutSummary({
    required this.date,
    this.fixedPay = 0,
    this.giftBonus = 0,
    this.totalPayout = 0,
    this.callsCompleted = 0,
    this.totalTalkSeconds = 0,
    this.avgCallDurationSeconds = 0,
    this.availablePaise = 0,
    this.pendingPaise = 0,
  });

  factory PayoutSummary.fromJson(Map<String, dynamic> json) => PayoutSummary(
    date: Json.date(json['date']) ?? DateTime.now(),
    fixedPay: Json.number(json['fixedPay']) ?? 0,
    giftBonus: Json.number(json['giftBonus']) ?? 0,
    totalPayout: Json.number(json['totalPayout']) ?? 0,
    callsCompleted: Json.integer(json['callsCompleted']) ?? 0,
    totalTalkSeconds: Json.integer(json['totalTalkSeconds']) ?? 0,
    avgCallDurationSeconds: Json.integer(json['avgCallDurationSeconds']) ?? 0,
    availablePaise: Json.integer(json['availablePaise']) ?? 0,
    pendingPaise: Json.integer(json['pendingPaise']) ?? 0,
  );

  final DateTime date;
  final num fixedPay;
  final num giftBonus;
  final num totalPayout;
  @override
  final int callsCompleted;
  @override
  final int totalTalkSeconds;
  @override
  final int avgCallDurationSeconds;
  final int availablePaise;
  final int pendingPaise;

  @override
  List<Object?> get props => [
    date,
    fixedPay,
    giftBonus,
    totalPayout,
    callsCompleted,
    totalTalkSeconds,
    avgCallDurationSeconds,
    availablePaise,
    pendingPaise,
  ];
}

/// `GET /partners/gifts/summary`: one day's gift totals.
class GiftSummary extends Equatable {
  const GiftSummary({
    this.giftsCount = 0,
    this.giftDiamonds = 0,
    this.bonusInr = 0,
    this.sharePercent = 50,
  });

  factory GiftSummary.fromJson(Map<String, dynamic> json) => GiftSummary(
    giftsCount: Json.integer(json['giftsCount']) ?? 0,
    giftDiamonds: Json.integer(json['giftDiamondsTotal']) ?? 0,
    bonusInr: Json.number(json['bonusTotalInr']) ?? 0,
  );

  final int giftsCount;

  /// Total value of gifts received, in diamonds.
  final int giftDiamonds;

  /// The partner's bonus from those gifts, in rupees.
  final num bonusInr;

  /// Partners keep half of each gift's value.
  final int sharePercent;

  @override
  List<Object?> get props => [giftsCount, giftDiamonds, bonusInr, sharePercent];
}
