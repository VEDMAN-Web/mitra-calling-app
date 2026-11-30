import 'package:dio/dio.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/chat_message.dart';
import '../models/chat_preview.dart';

class ChatRepository {
  ChatRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;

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
