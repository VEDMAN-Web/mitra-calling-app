import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/socket_service.dart';
import '../../core/utils/json_parsing.dart';
import '../models/call_record.dart';
import '../models/chat_models.dart';
import '../models/paginated_list.dart';
import '../services/chat_api_service.dart';
import '../services/chat_socket_service.dart';

/// Partner conversations, messages and call history: history over REST,
/// live messages over the shared socket.
class ChatRepository {
  ChatRepository({
    required this._api,
    required this._socket,
    required this._realtime,
  });

  factory ChatRepository.fromClient(ApiClient client, SocketService socket) =>
      ChatRepository(
        api: ChatApiService(client),
        socket: socket,
        realtime: ChatSocketService(socket),
      );

  final ChatApiService _api;
  final SocketService _socket;
  final ChatSocketService _realtime;

  /// The conversation open on screen, if any. Its new messages don't add
  /// to the unread badge in the chat list.
  String? openConversationId;

  static const int messagesPageSize = 50;

  Future<PaginatedList<ChatPreview>> fetchChats({
    int page = 1,
    int limit = 10,
  }) async => PaginatedList.fromJson(
    await _api.getChats(page: page, limit: limit),
    itemsKey: 'conversations',
    itemFromJson: ChatPreview.fromJson,
    fallbackPage: page,
    fallbackLimit: limit,
  );

  /// A page of messages, oldest to newest. Also marks the chat as read.
  Future<PaginatedList<ChatMessage>> fetchMessages(
    String conversationId, {
    int page = 1,
    int limit = messagesPageSize,
  }) async => PaginatedList.fromJson(
    await _api.getMessages(conversationId, page: page, limit: limit),
    itemsKey: 'messages',
    itemFromJson: ChatMessage.fromJson,
    fallbackPage: page,
    fallbackLimit: limit,
  );

  Future<PaginatedList<CallRecord>> fetchCallHistory({
    CallStatus? status,
    int page = 1,
    int limit = 20,
  }) async => PaginatedList.fromJson(
    await _api.getCallHistory(status: status?.name, page: page, limit: limit),
    itemsKey: 'calls',
    itemFromJson: CallRecord.fromJson,
    fallbackPage: page,
    fallbackLimit: limit,
  );

  /// Holds the realtime connection open; pair with [disconnect].
  void connect() => _socket.acquire();

  /// Releases [connect]; the socket closes when nothing holds it.
  void disconnect() => _socket.release();

  /// Fires when the connection comes back after a drop, so screens can
  /// reload what they missed.
  Stream<void> get reconnected => _socket.reconnected;

  /// Every `message:new` for the partner's conversations, including the
  /// partner's own sends, call logs and gift entries.
  Stream<IncomingChatMessage> get incomingMessages => _realtime.newMessages
      .map(IncomingChatMessage.tryParse)
      .where((m) => m != null)
      .cast<IncomingChatMessage>();

  /// Sends [text] with `message:send` and returns the saved message.
  ///
  /// Throws an [ApiException] with the server's error, or when offline or
  /// the server doesn't answer in time.
  Future<ChatMessage> sendMessage(String conversationId, String text) async {
    final response = Json.map(
      await _realtime.sendMessage(conversationId, text.trim()),
    );
    final error = Json.string(response['error']);
    if (error != null && error.isNotEmpty) {
      throw ApiException(error, type: ApiErrorType.badRequest);
    }
    final saved = Json.map(response['message']);
    if (saved.isEmpty) {
      throw const ApiException(SocketService.timeoutMessage);
    }
    return ChatMessage.fromJson(saved);
  }
}
