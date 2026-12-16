/// All API paths, relative to [ApiConfig.baseUrl].
class ApiEndpoints {
  ApiEndpoints._();

  static const String guestLogin = '/api/auth/guest';

  /// POST `{email}`: sends a login OTP to that email (200 `{message, email,
  /// expiresInMinutes}`; 400 `{message}` for an invalid email).
  static const String emailOtpRequest = '/api/auth/email/otp/request';

  /// POST `{email}`: a fresh OTP replaces the earlier one (same answers).
  static const String emailOtpResend = '/api/auth/email/otp/resend';

  /// POST `{email, otp}`: 200 `{token, user, isNewUser}` (the user is
  /// created on the first login); 400 `{message}` for an invalid or expired
  /// OTP.
  static const String emailOtpVerify = '/api/auth/email/otp/verify';

  /// POST (Bearer token): ends the current login on the server.
  static const String logout = '/api/auth/logout';
  static const String coinPackages = '/api/coins/packages';
  static const String coinBalance = '/api/coins/balance';
  static const String coinPurchase = '/api/coins/purchase';
  static const String diamondBalance = '/api/diamonds/balance';
  static const String diamondPackages = '/api/diamonds/packages';
  static const String diamondPurchase = '/api/diamonds/purchase';
  static const String diamondRazorpayOrder = '/api/diamonds/razorpay/order';
  static const String diamondRazorpayVerify = '/api/diamonds/razorpay/verify';
  static const String myProfile = '/api/users/me';
  static const String discover = '/api/discover';
  static const String favorites = '/api/discover/favorites';

  /// GET `?limit=`: the Reels feed (`{reels: [...]}`), Bearer token.
  static const String reels = '/api/discover/reels';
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

  /// POST multipart/form-data (field `image`, ≤2MB, `image/*` only): adds a
  /// photo message to the conversation as this user. `201 {conversationId,
  /// message}`; the server also broadcasts it as `message:new`.
  static String chatImageMessage(String conversationId) =>
      '${chatMessages(conversationId)}/image';

  /// GET returns one partner's full profile.
  static String partnerDetails(String partnerId) =>
      '$discover/${Uri.encodeComponent(partnerId)}';

  /// POST toggles the favorite flag for one profile.
  /// GET: the partner's call videos.
  static String partnerVideos(String partnerId) =>
      '$discover/${Uri.encodeComponent(partnerId)}/videos';

  /// GET: the partner's next unwatched video, skipping the real-call check.
  static String partnerVideosFallback(String partnerId) =>
      '${partnerVideos(partnerId)}/fallback';

  /// POST `{url}`: records that one of the partner's videos was watched.
  static String partnerVideoWatched(String partnerId) =>
      '${partnerVideos(partnerId)}/watched';

  static String favorite(String profileId) =>
      '$discover/${Uri.encodeComponent(profileId)}/favorite';

  /// POST `{partnerId}`: whether the user has enough diamonds for a call
  /// with that partner (`{hasEnoughDiamonds}`).
  static const String checkCallEligibility = '/api/calls/check-eligibility';

  /// POST `{partnerId}`: an Agora channel and token only (no ringing, no
  /// call record), for the connection behind a partner's video. ASSUMED
  /// path and shape (see `CallToken`): confirm against the backend.
  static const String callToken = '/api/calls/agora-token';

  /// POST `{callId}`: stops the video publisher of a [callToken] call.
  static const String stopPublisher = '/api/calls/agora-publisher/stop';

  /// POST `{partnerId, reason, note?}`: reports a partner for admin review.
  /// `201 {report}`; `409` when this user already has an open report
  /// against that partner.
  static const String userReports = '/api/users/reports';

  /// POST, no body: blocks that partner (idempotent). `200
  /// {partnerId, blocked}`.
  static String blockPartner(String partnerId) =>
      '/api/users/blocks/${Uri.encodeComponent(partnerId)}';
}
