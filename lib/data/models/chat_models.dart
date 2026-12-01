import 'package:equatable/equatable.dart';

class ChatPreview extends Equatable {
  const ChatPreview({
    required this.id,
    required this.name,
    required this.lastMessage,
    required this.time,
    this.unreadCount = 0,
    this.isCallRequest = false,
    this.isOnline = true,
  });

  final String id;
  final String name;
  final String lastMessage;
  final String time;
  final int unreadCount;

  /// The user asked for a video call in this chat.
  final bool isCallRequest;
  final bool isOnline;

  @override
  List<Object?> get props => [
    id,
    name,
    lastMessage,
    time,
    unreadCount,
    isCallRequest,
    isOnline,
  ];
}

class ChatMessage extends Equatable {
  const ChatMessage({
    required this.text,
    required this.time,
    required this.isMine,
  });

  final String text;
  final String time;

  /// Sent by the partner (right, purple bubble).
  final bool isMine;

  @override
  List<Object?> get props => [text, time, isMine];
}
