import '../models/chat_models.dart';

/// Partner chats. Serves the sample conversations from the designs until the
/// chat API is connected; async so the blocs stay unchanged when it is.
class ChatRepository {
  ChatRepository();

  final Map<String, List<ChatMessage>> _messages = {
    'rahul': const [
      ChatMessage(text: 'Hi 😊', time: '10:24 PM', isMine: false),
      ChatMessage(
        text: 'Are you free for a video call?',
        time: '10:25 PM',
        isMine: false,
      ),
      ChatMessage(text: 'Yes, I’m free now 🙂', time: '10:26 PM', isMine: true),
    ],
  };

  Future<List<ChatPreview>> fetchChats() async => const [
    ChatPreview(
      id: 'rahul',
      name: 'Rahul',
      lastMessage: 'Call request • 2m',
      time: '2m',
      unreadCount: 1,
      isCallRequest: true,
    ),
    ChatPreview(id: 'amit', name: 'Amit', lastMessage: 'Hi 👋', time: '6m'),
    ChatPreview(
      id: 'vikas',
      name: 'Vikas',
      lastMessage: 'Can we talk now?',
      time: '10m',
      unreadCount: 2,
      isCallRequest: true,
    ),
    ChatPreview(
      id: 'rohit',
      name: 'Rohit',
      lastMessage: 'Gift sent: Sticker 🎁',
      time: '18m',
      unreadCount: 1,
    ),
    ChatPreview(
      id: 'karan',
      name: 'Karan',
      lastMessage: 'You free tonight?',
      time: '25m',
      isCallRequest: true,
    ),
  ];

  /// Totals behind the filter chips (the list above is the latest page).
  Future<({int all, int unread, int calls})> fetchCounts() async =>
      (all: 12, unread: 4, calls: 3);

  Future<List<ChatMessage>> fetchMessages(String chatId) async =>
      List.unmodifiable(_messages[chatId] ?? const <ChatMessage>[]);

  Future<ChatMessage> sendMessage(
    String chatId,
    String text,
    String time,
  ) async {
    final message = ChatMessage(text: text, time: time, isMine: true);
    _messages[chatId] = [...?_messages[chatId], message];
    return message;
  }
}
