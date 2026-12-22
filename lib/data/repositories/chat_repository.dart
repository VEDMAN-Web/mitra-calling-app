import 'package:dio/dio.dart';

import '../../core/network/api_config.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/api_service.dart';
import '../../core/network/chat_socket_service.dart';
import '../models/chat_message.dart';
import '../models/chat_preview.dart';

class ChatRepository {
  ChatRepository({required ApiService apiService, ChatSocketService? socket})
    : _api = apiService,
      _socket = socket;

  final ApiService _api;

  /// Real-time chat (Socket.IO). Null (tests): no live updates, and
  /// [sendMessage] fails.
  final ChatSocketService? _socket;

  /// `message:new`: every new message of the user's conversations (sent by
  /// either side, call records included), each once.
  Stream<IncomingChatMessage> get incomingMessages =>
      _socket?.messages ?? const Stream.empty();

  /// The live connection came back after a loss: messages may have been
  /// missed meanwhile, so lists should reload.
  Stream<void> get reconnected => _socket?.reconnected ?? const Stream.empty();

  /// The chat socket is connected (sending over it can work).
  bool get isLiveConnected => _socket?.isConnected ?? false;

  /// `POST /api/chats/message` `{partnerId, message, chatRole: "user"}`:
  /// sends as this user, creating the conversation with [partnerId] when
  /// there is none yet. Returns `{conversationId, message}`; the server
  /// also broadcasts it as `message:new`. Throws `ApiException`.
  Future<({String conversationId, ChatMessage message})> sendUserMessage({
    required String partnerId,
    required String message,
  }) async {
    final response = await _api.post(
      ApiEndpoints.chatMessage,
      data: {'partnerId': partnerId, 'message': message, 'chatRole': 'user'},
    );
    final data = response.data;
    final saved = data is Map ? data['message'] : null;
    final conversationId = data is Map ? '${data['conversationId'] ?? ''}' : '';
    if (saved is! Map || conversationId.isEmpty) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return (
      conversationId: conversationId,
      message: ChatMessage.fromJson(Map<String, dynamic>.from(saved)),
    );
  }

  /// `POST /api/chats/{conversationId}/messages/image` as multipart
  /// (field `image`, ≤2MB, `image/*` only): sends a photo as this user to
  /// an existing conversation. The server also broadcasts it as
  /// `message:new`. Throws `ApiException` on failure (oversized, not an
  /// image, not a participant, ...).
  Future<ChatMessage> sendImageMessage({
    required String conversationId,
    required String imagePath,
  }) async {
    final form = FormData.fromMap({});
    form.files.add(MapEntry('image', await MultipartFile.fromFile(imagePath)));
    final response = await _api.post(
      ApiEndpoints.chatImageMessage(conversationId),
      data: form,
      options: Options(
        contentType: Headers.multipartFormDataContentType,
        sendTimeout: ApiConfig.uploadTimeout,
        receiveTimeout: ApiConfig.uploadTimeout,
      ),
    );
    final data = response.data;
    final saved = data is Map ? data['message'] : null;
    if (saved is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return ChatMessage.fromJson(Map<String, dynamic>.from(saved));
  }

  /// `message:send` `{conversationId, text}` over the socket; the saved
  /// message from the ack. Throws `ApiException` on failure (e.g. blocked
  /// by the partner, no connection).
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String text,
  }) {
    final socket = _socket;
    if (socket == null) {
      return Future.error(
        ApiException(
          AppStrings.socketNoConnection,
          type: ApiErrorType.noConnection,
        ),
      );
    }
    return socket.sendMessage(conversationId: conversationId, text: text);
  }

  /// `GET /api/chats?page=&limit=`: one page of the user's conversations
  /// (page 1 = first). Throws `ApiException` on failure. The Bearer token is
  /// attached by the Dio interceptor.
  Future<List<ChatPreview>> getChats({int page = 1, int limit = 10}) async {
    final response = await _api.get(
      ApiEndpoints.chats,
      queryParameters: {'page': page, 'limit': limit},
      options: Options(headers: {'Accept': '*/*'}),
    );
    return ChatPreview.listFromJson(response.data);
  }

  /// `GET /api/chats/{id}/messages?page=&limit=`: one page of a chat's
  /// messages (page 1 = newest). Throws `ApiException` on failure.
  Future<ChatMessagesResponse> getMessages(
    String conversationId, {
    int page = 1,
    int limit = 30,
  }) async {
    final response = await _api.get(
      ApiEndpoints.chatMessages(conversationId),
      queryParameters: {'page': page, 'limit': limit},
      options: Options(headers: {'Accept': '*/*'}),
    );
    return ChatMessagesResponse.fromJson(response.data);
  }

  /// The conversation with [partnerId] from `GET /api/chats` (page by
  /// page, until found or no more pages), or null when there is none yet.
  /// Throws `ApiException` on failure.
  Future<ChatPreview?> findChatWithPartner(
    String partnerId, {
    int limit = 50,
    int maxPages = 20,
  }) async {
    for (var page = 1; page <= maxPages; page++) {
      final chats = await getChats(page: page, limit: limit);
      for (final chat in chats) {
        if (chat.partnerId == partnerId) return chat;
      }
      if (chats.length < limit) return null;
    }
    return null;
  }

  /// `POST /api/chats/message` with `{partnerId, message, chatRole}`: saves
  /// a message the partner sent ([chatRole] `partner`). Throws
  /// `ApiException` on failure.
  Future<void> sendPartnerMessage({
    required String partnerId,
    required String message,
  }) async {
    await _api.post(
      ApiEndpoints.chatMessage,
      data: {'partnerId': partnerId, 'message': message, 'chatRole': 'partner'},
    );
  }
}
