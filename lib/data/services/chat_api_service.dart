import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_endpoints.dart';

/// Partner Chats and Partner Calls endpoints.
class ChatApiService {
  const ChatApiService(this._client);

  final ApiClient _client;

  Future<dynamic> getChats({required int page, required int limit}) =>
      _client.get(ApiEndpoints.chats, query: {'page': page, 'limit': limit});

  Future<dynamic> getMessages(
    String conversationId, {
    required int page,
    required int limit,
  }) => _client.get(
    ApiEndpoints.chatMessages(conversationId),
    query: {'page': page, 'limit': limit},
  );

  /// `POST /partners/chats/{id}/messages/image`: the only REST way to send
  /// a message (text goes over the socket).
  Future<dynamic> sendImage(String conversationId, String imagePath) =>
      _client.multipart(
        ApiEndpoints.chatImage(conversationId),
        files: [UploadFile(field: 'image', path: imagePath)],
        sendTimeout: ApiConfig.photoUploadTimeout,
        receiveTimeout: ApiConfig.photoUploadTimeout,
      );

  Future<dynamic> getCallHistory({
    String? status,
    required int page,
    required int limit,
  }) => _client.get(
    ApiEndpoints.callHistory,
    query: {'status': status, 'page': page, 'limit': limit},
  );
}
