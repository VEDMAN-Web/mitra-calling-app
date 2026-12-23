import 'package:equatable/equatable.dart';

/// One free floating video-call emoji returned by `GET /api/calls/emojis`.
class CallEmoji extends Equatable {
  const CallEmoji({
    required this.id,
    required this.emoji,
    this.label = '',
    this.sortOrder = 0,
  });

  final String id;
  final String emoji;
  final String label;
  final int sortOrder;

  factory CallEmoji.fromJson(Map<String, dynamic> json) {
    final rawSort = json['sortOrder'];
    return CallEmoji(
      id: '${json['id'] ?? json['_id'] ?? ''}',
      emoji: '${json['emoji'] ?? ''}'.trim(),
      label: '${json['label'] ?? ''}'.trim(),
      sortOrder: rawSort is num
          ? rawSort.toInt()
          : (int.tryParse('$rawSort') ?? 0),
    );
  }

  static List<CallEmoji> listFromJson(Object? json) {
    if (json is! Map) return const [];
    final rawList = json['emojis'];
    if (rawList is! List) return const [];
    final items = <CallEmoji>[
      for (final item in rawList)
        if (item is Map)
          CallEmoji.fromJson(Map<String, dynamic>.from(item)),
    ].where((e) => e.emoji.isNotEmpty).toList();
    items.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return items;
  }

  @override
  List<Object?> get props => [id, emoji, label, sortOrder];
}

/// Live `call:emoji` broadcast from the server over Socket.IO.
class CallEmojiReaction extends Equatable {
  const CallEmojiReaction({
    required this.callId,
    required this.emoji,
    this.emojiId = '',
    this.label = '',
    this.senderRole = '',
    this.senderId = '',
  });

  final String callId;
  final String emojiId;
  final String emoji;
  final String label;
  final String senderRole;
  final String senderId;

  static CallEmojiReaction? fromPayload(Map<String, dynamic> data) {
    final emoji = '${data['emoji'] ?? ''}'.trim();
    if (emoji.isEmpty) return null;
    final rawCall = data['call'];
    final callId =
        '${data['callId'] ?? data['call_id'] ?? data['id'] ?? (rawCall is Map ? (rawCall['_id'] ?? rawCall['id']) : null) ?? ''}'
            .trim();
    return CallEmojiReaction(
      callId: callId,
      emojiId: '${data['emojiId'] ?? ''}'.trim(),
      emoji: emoji,
      label: '${data['label'] ?? ''}'.trim(),
      senderRole: '${data['senderRole'] ?? ''}'.trim().toLowerCase(),
      senderId: '${data['senderId'] ?? ''}'.trim(),
    );
  }

  @override
  List<Object?> get props => [
    callId,
    emojiId,
    emoji,
    label,
    senderRole,
    senderId,
  ];
}
