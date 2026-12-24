import 'dart:io';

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

  /// Fallback limit (in MB) used before `GET /api/chats` has returned
  /// `maxImageMb`.
  static const double defaultMaxImageMb = 3;

  double _maxImageMb = defaultMaxImageMb;

  /// Latest configured max chat image size (in MB) from `GET /api/chats`,
  /// defaulting to [defaultMaxImageMb] (`3` MB).
  double get maxImageMb => _maxImageMb;

  /// Max allowed chat image size in bytes (`maxImageMb * 1024 * 1024`).
  int get maxImageBytes => (_maxImageMb * 1024 * 1024).round();

  String get _maxImageMbLabel => _maxImageMb == _maxImageMb.roundToDouble()
      ? '${_maxImageMb.toInt()}'
      : '$_maxImageMb';

  /// `POST /api/chats/{conversationId}/messages/image` as multipart
  /// (field `image`, ≤[maxImageMb] MB, `image/*` only): sends a photo as this
  /// user to an existing conversation. The server also broadcasts it as
  /// `message:new`. Throws `ApiException` on failure (oversized, not an
  /// image, not a participant, ...).
  Future<ChatMessage> sendImageMessage({
    required String conversationId,
    required String imagePath,
  }) async {
    final file = File(imagePath);
    if (file.existsSync()) {
      final sizeBytes = file.lengthSync();
      if (sizeBytes > maxImageBytes) {
        throw ApiException(
          AppStrings.chatImageTooLarge(_maxImageMbLabel),
          type: ApiErrorType.client,
          statusCode: 400,
        );
      }
    }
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
    final data = response.data;
    if (data is Map) {
      final rawLimit = data['maxImageMb'];
      if (rawLimit is num && rawLimit > 0) {
        _maxImageMb = rawLimit.toDouble();
      }
    }
    return ChatPreview.listFromJson(data);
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

  /// Finds an existing conversation by its [conversationId] from
  /// `GET /api/chats` (used when opening a chat from a push notification).
  Future<ChatPreview?> findChatById(
    String conversationId, {
    int limit = 50,
    int maxPages = 20,
  }) async {
    final target = conversationId.trim();
    if (target.isEmpty) return null;
    for (var page = 1; page <= maxPages; page++) {
      final chats = await getChats(page: page, limit: limit);
      for (final chat in chats) {
        if (chat.id == target) return chat;
      }
      if (chats.length < limit) return null;
    }
    return null;
  }

  /// `GET /api/quick-messages`: returns non-empty `text` strings from the
  /// server's `{messages: [{id, text, sortOrder}]}` response. Throws
  /// `ApiException` on failure.
  Future<List<String>> getQuickMessages() async {
    final response = await _api.get(
      ApiEndpoints.quickMessages,
      options: Options(headers: {'Accept': '*/*'}),
    );
    final data = response.data;
    final rawList = switch (data) {
      Map() => data['messages'] ??
          (data['data'] is Map ? (data['data'] as Map)['messages'] : data['data']),
      List() => data,
      _ => null,
    };
    if (rawList is! List) return const [];
    final items = <String>[];
    for (final item in rawList) {
      if (item is Map) {
        final text = '${item['text'] ?? ''}'.trim();
        if (text.isNotEmpty) items.add(text);
      } else if (item is String && item.trim().isNotEmpty) {
        items.add(item.trim());
      }
    }
    return items;
  }

  /// `POST /api/chats/message` with `{partnerId, message, chatRole: "partner"}`:
  /// saves a message the partner sent and returns `{conversationId, message}`
  /// when present in the response. Throws `ApiException` on failure.
  Future<({String conversationId, ChatMessage? message})>
  sendPartnerMessageWithResult({
    required String partnerId,
    required String message,
  }) async {
    final response = await _api.post(
      ApiEndpoints.chatMessage,
      data: {'partnerId': partnerId, 'message': message, 'chatRole': 'partner'},
    );
    final data = response.data;
    if (data is Map) {
      final rawMsg = data['message'];
      final savedMsg = rawMsg is Map
          ? ChatMessage.fromJson(Map<String, dynamic>.from(rawMsg))
          : null;
      final convId =
          '${data['conversationId'] ?? (rawMsg is Map ? rawMsg['conversationId'] : null) ?? ''}'
              .trim();
      return (conversationId: convId, message: savedMsg);
    }
    return (conversationId: '', message: null);
  }

  /// `POST /api/chats/message` with `{partnerId, message, chatRole}`: saves
  /// a message the partner sent ([chatRole] `partner`). Throws
  /// `ApiException` on failure.
  Future<void> sendPartnerMessage({
    required String partnerId,
    required String message,
  }) async {
    await sendPartnerMessageWithResult(partnerId: partnerId, message: message);
  }
}
