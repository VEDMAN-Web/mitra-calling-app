import 'package:equatable/equatable.dart';

import '../../core/network/api_config.dart';
import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';

/// Kind of one chat message.
enum ChatMessageType { text, image, call }

/// One message of `GET /api/chats/{id}/messages`:
/// `{_id, senderRole, type, text?, imageUrl?, call?: {status,
/// durationSeconds?}, createdAt}`.
class ChatMessage extends Equatable {
  const ChatMessage({
    required this.id,
    required this.type,
    required this.fromMe,
    this.text = '',
    this.imageUrl,
    this.callStatus = '',
    this.callSeconds,
    this.createdAt,
  });

  final String id;
  final ChatMessageType type;

  /// Sent by this user (`senderRole: user`), shown on the right.
  final bool fromMe;
  final String text;

  /// Image messages: the photo's full URL (already absolute from the API;
  /// [ApiConfig.resolveUrl] is applied anyway in case a relative path ever
  /// comes through).
  final String? imageUrl;

  /// Call messages: `answered`, `declined`, `missed`, ...
  final String callStatus;
  final int? callSeconds;
  final DateTime? createdAt;

  bool get isAnsweredCall => callStatus == 'answered';

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final call = json['call'];
    final c = call is Map ? call : const {};
    final seconds = c['durationSeconds'];
    final rawImage = json['imageUrl'];
    final imageUrl = rawImage is String && rawImage.trim().isNotEmpty
        ? ApiConfig.resolveUrl(rawImage.trim())
        : null;
    final rawType = '${json['type'] ?? ''}';
    final ChatMessageType type;
    if (rawType == 'call' || call is Map) {
      type = ChatMessageType.call;
    } else if (rawType == 'image' || imageUrl != null) {
      type = ChatMessageType.image;
    } else {
      type = ChatMessageType.text;
    }
    return ChatMessage(
      id: '${json['_id'] ?? json['id'] ?? ''}',
      type: type,
      fromMe: '${json['senderRole'] ?? 'user'}' == 'user',
      text: '${json['text'] ?? ''}',
      imageUrl: imageUrl,
      callStatus: '${c['status'] ?? ''}'.toLowerCase(),
      callSeconds: seconds is num ? seconds.toInt() : int.tryParse('$seconds'),
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}')?.toLocal(),
    );
  }

  @override
  List<Object?> get props => [
    id,
    type,
    fromMe,
    text,
    imageUrl,
    callStatus,
    callSeconds,
    createdAt,
  ];
}

/// Body of `GET /api/chats/{id}/messages?page=&limit=`:
/// `{page, limit, messages: [...]}` (oldest first within the page).
class ChatMessagesResponse extends Equatable {
  const ChatMessagesResponse({
    required this.page,
    required this.limit,
    required this.messages,
    this.isBlocked = false,
    this.partnerId = '',
  });

  final int page;
  final int limit;
  final List<ChatMessage> messages;

  /// Whether **this user** has blocked this conversation's partner.
  final bool isBlocked;

  /// Partner id echoed by `GET /api/chats/{conversationId}/messages`.
  final String partnerId;

  /// No total is sent: a full page means older messages may exist.
  bool get hasMore => limit > 0 && messages.length >= limit;

  factory ChatMessagesResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    int toInt(Object? v, int fallback) =>
        v is num ? v.toInt() : int.tryParse('$v') ?? fallback;
    final list = json['messages'];
    return ChatMessagesResponse(
      page: toInt(json['page'], 1),
      limit: toInt(json['limit'], 0),
      isBlocked: json['isBlocked'] == true,
      partnerId: '${json['partnerId'] ?? ''}'.trim(),
      messages: [
        if (list is List)
          for (final item in list)
            if (item is Map)
              ChatMessage.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }

  @override
  List<Object?> get props => [page, limit, messages, isBlocked, partnerId];
}
