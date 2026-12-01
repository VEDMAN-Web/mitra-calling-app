/// All API paths, relative to [ApiConfig.baseUrl].
class ApiEndpoints {
  ApiEndpoints._();

  static const String guestLogin = '/api/auth/guest';

  /// POST (Bearer token): ends the current login on the server.
  static const String logout = '/api/auth/logout';
  static const String coinPackages = '/api/coins/packages';
  static const String coinBalance = '/api/coins/balance';
  static const String coinPurchase = '/api/coins/purchase';
  static const String diamondBalance = '/api/diamonds/balance';
  static const String diamondPackages = '/api/diamonds/packages';
  static const String diamondPurchase = '/api/diamonds/purchase';
  static const String myProfile = '/api/users/me';
  static const String discover = '/api/discover';
  static const String favorites = '/api/discover/favorites';
  static const String chats = '/api/chats';

  /// POST `{partnerId, message, chatRole}`: adds a message to the chat with
  /// that partner.
  static const String chatMessage = '$chats/message';

  /// POST `{status, callerRole, durationSeconds}`: logs one call's outcome.
  static String callLog(String partnerId) =>
      '$chats/${Uri.encodeComponent(partnerId)}/call-log';

  /// GET `?page=&limit=`: one conversation's messages (page 1 = newest).
  /// The server identifies the chat by the conversation id from
  /// `GET /api/chats`.
  static String chatMessages(String conversationId) =>
      '$chats/${Uri.encodeComponent(conversationId)}/messages';

  /// GET returns one partner's full profile.
  static String partnerDetails(String partnerId) =>
      '$discover/${Uri.encodeComponent(partnerId)}';

  /// POST toggles the favorite flag for one profile.
  /// GET: the partner's call videos.
  static String partnerVideos(String partnerId) =>
      '$discover/${Uri.encodeComponent(partnerId)}/videos';

  /// POST `{url}`: records that one of the partner's videos was watched.
  static String partnerVideoWatched(String partnerId) =>
      '${partnerVideos(partnerId)}/watched';

  static String favorite(String profileId) =>
      '$discover/${Uri.encodeComponent(profileId)}/favorite';
}
