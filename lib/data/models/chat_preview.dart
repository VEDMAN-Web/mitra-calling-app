import 'package:equatable/equatable.dart';

import '../../core/network/api_config.dart';
import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';

class ChatPreview extends Equatable {
  const ChatPreview({
    required this.id,
    required this.name,
    required this.message,
    required this.time,
    required this.avatar,
    this.partnerId = '',
    this.unread = 0,
    this.isBlocked = false,
  });

  final String id;
  final String name;
  final String message;
  final String time;

  /// Avatar image URL (resolved against the API base URL), or an asset
  /// path.
  final String avatar;

  /// The other person's id.
  final String partnerId;
  final int unread;

  /// Whether **this user** has blocked this partner.
  final bool isBlocked;

  /// One item of `GET /api/chats` → `conversations`:
  /// `{id, other: {id, name, avatarUrl}, lastMessage: {text, createdAt},
  /// unreadCount}`.
  factory ChatPreview.fromJson(Map<String, dynamic> json, {DateTime? now}) {
    final other = json['other'];
    final last = json['lastMessage'];
    final o = other is Map ? other : const {};
    final l = last is Map ? last : const {};
    final unread = json['unreadCount'];
    var rawAvatar = '${o['avatarUrl'] ?? ''}'.trim();
    if (o['isReal'] == false && o['assets'] is List) {
      for (final asset in o['assets'] as List) {
        if (asset is String && asset.trim().isNotEmpty) {
          rawAvatar = asset.trim();
          break;
        }
      }
    }
    final rawName = '${o['name'] ?? ''}'.trim();
    return ChatPreview(
      id: '${json['id'] ?? json['_id'] ?? ''}',
      partnerId: '${o['id'] ?? o['_id'] ?? ''}',
      name: rawName.isEmpty ? 'Unknown' : rawName,
      avatar: rawAvatar.isEmpty ? '' : ApiConfig.resolveUrl(rawAvatar),
      message: '${l['text'] ?? ''}',
      time: formatTime(
        DateTime.tryParse('${l['createdAt'] ?? ''}')?.toLocal(),
        now ?? DateTime.now(),
      ),
      unread: unread is num ? unread.toInt() : int.tryParse('$unread') ?? 0,
      isBlocked: json['isBlocked'] == true,
    );
  }

  ChatPreview copyWith({String? avatar, bool? isBlocked}) => ChatPreview(
    id: id,
    partnerId: partnerId,
    name: name,
    message: message,
    time: time,
    avatar: avatar ?? this.avatar,
    unread: unread,
    isBlocked: isBlocked ?? this.isBlocked,
  );

  /// Body of `GET /api/chats`: `{conversations: [...]}`.
  static List<ChatPreview> listFromJson(Object? json, {DateTime? now}) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final list = json['conversations'];
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map)
          ChatPreview.fromJson(Map<String, dynamic>.from(item), now: now),
    ];
  }

  /// "Now" (under a minute), "HH:mm" today, "Yesterday", or "dd/MM/yyyy".
  static String formatTime(DateTime? time, DateTime now) {
    if (time == null) return '';
    if (now.difference(time).inMinutes < 1) return 'Now';
    String two(int n) => n.toString().padLeft(2, '0');
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(time.year, time.month, time.day);
    final days = today.difference(day).inDays;
    if (days == 0) return '${two(time.hour)}:${two(time.minute)}';
    if (days == 1) return 'Yesterday';
    return '${two(time.day)}/${two(time.month)}/${time.year}';
  }

  @override
  List<Object?> get props => [
    id,
    partnerId,
    name,
    message,
    time,
    avatar,
    unread,
    isBlocked,
  ];
}
