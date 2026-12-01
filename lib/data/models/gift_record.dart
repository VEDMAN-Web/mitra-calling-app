import 'package:equatable/equatable.dart';

/// A gift a user sent during a chat or call.
class GiftRecord extends Equatable {
  const GiftRecord({
    required this.name,
    required this.emoji,
    required this.from,
    required this.time,
    required this.value,
    this.sharePercent = 50,
  });

  final String name;
  final String emoji;
  final String from;
  final String time;

  /// What the user paid for the gift, in rupees.
  final int value;
  final int sharePercent;

  int get bonus => value * sharePercent ~/ 100;

  @override
  List<Object?> get props => [name, emoji, from, time, value, sharePercent];
}
