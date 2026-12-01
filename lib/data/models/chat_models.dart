import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/json_parsing.dart';

/// One conversation row (`GET /partners/chats` item).
class ChatPreview extends Equatable {
  const ChatPreview({
    required this.id,
    required this.name,
    required this.lastMessage,
    required this.time,
    this.userId = '',
    this.unreadCount = 0,
    this.isCallRequest = false,
    this.isOnline = false,
    this.lastActivity,
  });

  factory ChatPreview.fromJson(Map<String, dynamic> json) {
    final user = Json.map(
      Json.pick(json, const ['user', 'otherUser', 'participant', 'userId']),
    );
    final last = json['lastMessage'];
    final lastMap = Json.map(last);
    final lastText = last is String
        ? last
        : (Json.string(lastMap['text']) ?? '');
    final lastType = Json.string(lastMap['type']) ?? '';
    final activity = Json.date(
      Json.pick(json, const ['lastMessageAt', 'updatedAt']) ??
          lastMap['createdAt'],
    );
    return ChatPreview(
      id: Json.id(json['_id'] ?? json['id'] ?? json['conversationId']),
      userId: Json.id(user['_id'] ?? user['id'] ?? json['userId']),
      name: Json.string(user['name']) ?? Json.string(json['name']) ?? 'User',
      lastMessage: lastText,
      time: activity == null ? '' : Formatters.relative(activity),
      unreadCount: Json.integer(json['unreadCount']) ?? 0,
      isCallRequest:
          Json.boolean(json['isCallRequest']) || lastType == 'call_request',
      isOnline: Json.boolean(user['isOnline']),
      lastActivity: activity,
    );
  }

  /// Conversation id.
  final String id;
  final String userId;
  final String name;
  final String lastMessage;
  final String time;
  final int unreadCount;

  /// The user asked for a video call in this chat.
  final bool isCallRequest;
  final bool isOnline;
  final DateTime? lastActivity;

  /// This row after [message] arrived. [countUnread] adds it to the unread
  /// badge (a message from the user while the chat isn't open).
  ChatPreview withMessage(ChatMessage message, {required bool countUnread}) {
    final at = message.createdAt ?? DateTime.now();
    return ChatPreview(
      id: id,
      userId: userId,
      name: name,
      lastMessage: message.text,
      time: Formatters.relative(at),
      unreadCount: countUnread ? unreadCount + 1 : unreadCount,
      isCallRequest: isCallRequest,
      isOnline: isOnline,
      lastActivity: at,
    );
  }

  ChatPreview markedRead() => ChatPreview(
    id: id,
    userId: userId,
    name: name,
    lastMessage: lastMessage,
    time: time,
    isCallRequest: isCallRequest,
    isOnline: isOnline,
    lastActivity: lastActivity,
  );

  @override
  List<Object?> get props => [
    id,
    userId,
    name,
    lastMessage,
    time,
    unreadCount,
    isCallRequest,
    isOnline,
    lastActivity,
  ];
}

class ChatMessage extends Equatable {
  const ChatMessage({
    required this.text,
    required this.time,
    required this.isMine,
    this.id = '',
    this.conversationId = '',
    this.isCallLog = false,
    this.createdAt,
  });

  /// Parses a message from chat history, a `message:send` ack or a
  /// `message:new` event. Call logs (`type: "call"`) get a readable text,
  /// since they carry no text of their own.
  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final createdAt = Json.date(json['createdAt']);
    final call = Json.map(json['call']);
    final isCall = Json.string(json['type']) == 'call' || call.isNotEmpty;
    return ChatMessage(
      id: Json.id(json['_id'] ?? json['id']),
      conversationId: Json.id(json['conversationId']),
      text: isCall ? _callText(call) : (Json.string(json['text']) ?? ''),
      time: createdAt == null ? '' : Formatters.time(createdAt),
      isMine: Json.string(json['senderRole']) == 'partner',
      isCallLog: isCall,
      createdAt: createdAt,
    );
  }

  static String _callText(Map<String, dynamic> call) {
    final seconds = Json.integer(call['durationSeconds']) ?? 0;
    return switch (Json.string(call['status'])) {
      'answered' =>
        seconds > 0
            ? AppStrings.callLogAnsweredFor(Formatters.talkTime(seconds))
            : AppStrings.callLogAnswered,
      'declined' => AppStrings.callLogDeclined,
      'missed' => AppStrings.callLogMissed,
      _ => AppStrings.callLogAnswered,
    };
  }

  final String id;
  final String conversationId;
  final String text;
  final String time;

  /// Sent by the partner (right, purple bubble).
  final bool isMine;

  /// A finished call's log entry (`type: "call"`).
  final bool isCallLog;
  final DateTime? createdAt;

  @override
  List<Object?> get props => [
    id,
    conversationId,
    text,
    time,
    isMine,
    isCallLog,
    createdAt,
  ];
}

/// A `message:new` event: a message for one of the partner's conversations.
class IncomingChatMessage extends Equatable {
  const IncomingChatMessage({
    required this.conversationId,
    required this.message,
  });

  /// Returns null when the payload has no message or conversation.
  static IncomingChatMessage? tryParse(Object? data) {
    final json = Json.map(data);
    final messageJson = Json.map(json['message']);
    if (messageJson.isEmpty) return null;
    final message = ChatMessage.fromJson(messageJson);
    final conversationId = Json.id(json['conversationId']).isNotEmpty
        ? Json.id(json['conversationId'])
        : message.conversationId;
    if (conversationId.isEmpty) return null;
    return IncomingChatMessage(
      conversationId: conversationId,
      message: message,
    );
  }

  final String conversationId;
  final ChatMessage message;

  @override
  List<Object?> get props => [conversationId, message];
}
