import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

/// A gift a user sent during a chat or call (`GET /partners/gifts` item).
class GiftRecord extends Equatable {
  const GiftRecord({
    required this.id,
    required this.name,
    required this.emoji,
    required this.from,
    required this.valueDiamonds,
    required this.bonus,
    this.createdAt,
  });

  factory GiftRecord.fromJson(Map<String, dynamic> json) {
    final from = json['from'];
    return GiftRecord(
      id: Json.id(json['id'] ?? json['_id']),
      name: Json.string(json['label']) ?? 'Gift',
      emoji: Json.string(json['emoji']) ?? '🎁',
      from: from is Map
          ? (Json.string(from['name']) ?? '')
          : (Json.string(from) ?? ''),
      valueDiamonds: Json.integer(json['valueDiamonds']) ?? 0,
      bonus: Json.number(json['bonusInr']) ?? 0,
      createdAt: Json.date(json['createdAt']),
    );
  }

  final String id;
  final String name;
  final String emoji;

  /// Sender's display name.
  final String from;

  /// What the user paid for the gift, in diamonds.
  final int valueDiamonds;

  /// The partner's bonus from this gift, in rupees.
  final num bonus;
  final DateTime? createdAt;

  @override
  List<Object?> get props => [
    id,
    name,
    emoji,
    from,
    valueDiamonds,
    bonus,
    createdAt,
  ];
}
