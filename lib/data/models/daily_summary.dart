import 'package:equatable/equatable.dart';

/// One day of partner earnings and KPIs (amounts in rupees).
class DailySummary extends Equatable {
  const DailySummary({
    required this.date,
    required this.fixedPay,
    required this.giftValue,
    required this.giftCount,
    required this.callsCompleted,
    required this.talkMinutes,
    required this.settlementStatus,
    this.giftSharePercent = 50,
  });

  final DateTime date;
  final int fixedPay;

  /// Total value of gifts users sent today.
  final int giftValue;
  final int giftCount;
  final int callsCompleted;
  final int talkMinutes;
  final String settlementStatus;
  final int giftSharePercent;

  int get giftBonus => giftValue * giftSharePercent ~/ 100;
  int get totalPayout => fixedPay + giftBonus;
  int get avgCallMinutes =>
      callsCompleted == 0 ? 0 : (talkMinutes / callsCompleted).round();

  @override
  List<Object?> get props => [
    date,
    fixedPay,
    giftValue,
    giftCount,
    callsCompleted,
    talkMinutes,
    settlementStatus,
    giftSharePercent,
  ];
}
