import 'dart:io';

import '../../core/constants/app_strings.dart';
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

  final Map<String, ChatPreview> _cachedChats = {};

  /// Last loaded preview for [conversationId], if already fetched.
  ChatPreview? cachedChat(String conversationId) =>
      _cachedChats[conversationId];

  /// Returns a cached [ChatPreview] for [conversationId], or a minimal
  /// fallback (using [senderName] when available) for push navigation.
  ChatPreview resolveChatPreview(
    String conversationId, {
    String? senderName,
  }) {
    final cached = _cachedChats[conversationId];
    if (cached != null) return cached;
    final cleanName = senderName?.trim();
    return ChatPreview(
      id: conversationId,
      name: (cleanName != null && cleanName.isNotEmpty) ? cleanName : 'User',
      lastMessage: '',
      time: '',
    );
  }

  /// Drops cached chat previews (e.g. on logout or session expiry).
  void clearCache() => _cachedChats.clear();

  static const int messagesPageSize = 50;

  /// Fallback max chat image size (in MB) when the server hasn't returned
  /// `maxImageMb` from `GET /partners/chats` yet.
  static const num defaultMaxImageMb = 3;

  num _maxImageMb = defaultMaxImageMb;

  /// Live max upload size (in MB) reported by `GET /partners/chats`.
  num get maxImageMb => _maxImageMb;

  /// Live max upload size in bytes derived from [maxImageMb].
  int get maxImageBytes => (_maxImageMb * 1024 * 1024).round();

  Future<PaginatedList<ChatPreview>> fetchChats({
    int page = 1,
    int limit = 10,
  }) async {
    final body = await _api.getChats(page: page, limit: limit);
    final serverLimit = Json.number(Json.map(body)['maxImageMb']);
    if (serverLimit != null && serverLimit > 0) {
      _maxImageMb = serverLimit;
    }
    final result = PaginatedList.fromJson(
      body,
      itemsKey: 'conversations',
      itemFromJson: ChatPreview.fromJson,
      fallbackPage: page,
      fallbackLimit: limit,
    );
    for (final chat in result.items) {
      if (chat.id.isNotEmpty) _cachedChats[chat.id] = chat;
    }
    return result;
  }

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

  /// Sends one image (`POST …/messages/image`, limited by [maxImageMb],
  /// default 3 MB) and returns the saved message. The server also broadcasts
  /// it as `message:new`, which the chat de-duplicates by id.
  ///
  /// Throws an [ApiException] when the file is too big (nothing is
  /// uploaded) or the server refuses it.
  Future<ChatMessage> sendImage(String conversationId, String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const ApiException(AppStrings.imageUnavailable);
    }
    if (await file.length() > maxImageBytes) {
      throw ApiException(
        AppStrings.imageTooLarge(_maxImageMb),
        type: ApiErrorType.badRequest,
      );
    }
    try {
      final body = Json.map(await _api.sendImage(conversationId, path));
      final saved = Json.map(body['message']);
      if (saved.isEmpty) throw const ApiException(AppStrings.imageUnavailable);
      return ChatMessage.fromJson(saved);
    } on ApiException catch (e) {
      if (e.isContentRejected &&
          e.message == ApiException.contentRejectedFallbackMessage) {
        throw ApiException(
          AppStrings.photoNotAllowed,
          type: e.type,
          statusCode: e.statusCode,
        );
      }
      rethrow;
    }
  }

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
