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
  static const String diamondHistory = '/api/diamonds/history';
  static const String diamondPackages = '/api/diamonds/packages';
  static const String diamondPurchase = '/api/diamonds/purchase';
  static const String diamondRazorpayOrder = '/api/diamonds/razorpay/order';
  static const String diamondRazorpayVerify = '/api/diamonds/razorpay/verify';

  /// POST `{productId, purchaseToken}`: checks a Google Play purchase and
  /// adds its diamonds once (same answer as [diamondRazorpayVerify]).
  static const String diamondGoogleVerify = '/api/diamonds/google/verify';
  static const String myProfile = '/api/users/me';
  static const String discover = '/api/discover';
  static const String favorites = '/api/discover/favorites';

  /// GET `?limit=`: the Reels feed (`{reels: [...]}`), Bearer token.
  static const String reels = '/api/discover/reels';
  static const String chats = '/api/chats';

  /// POST `{partnerId, message, chatRole}`: adds a message to the chat with
  /// that partner.
  static const String chatMessage = '$chats/message';

  /// GET: returns quick-message texts for simulated partner notifications
  /// (`{messages: [{id, text, sortOrder}]}`).
  static const String quickMessages = '/api/quick-messages';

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

  /// POST `{url}`: records that one of the partner's videos was watched (Reels
  /// screen only).
  static String partnerVideoWatched(String partnerId) =>
      '$discover/${Uri.encodeComponent(partnerId)}/videos/watched';

  static String favorite(String profileId) =>
      '$discover/${Uri.encodeComponent(profileId)}/favorite';

  /// POST `{giftId}`: sends a gift to that partner. `201 {diamondBalance, gift}`.
  static String sendGift(String partnerId) =>
      '$discover/${Uri.encodeComponent(partnerId)}/gift';

  /// POST `{partnerId}`: whether the user has enough diamonds for a call
  /// with that partner (`{hasEnoughDiamonds}`).
  static const String checkCallEligibility = '/api/calls/check-eligibility';

  /// POST `{partnerId, initiatedBy}` (`'user'` | `'partner'`): an Agora channel
  /// and token for the connection behind a partner's video.
  static const String callToken = '/api/calls/agora-token';

  /// POST `{partnerId, status: 'declined'|'missed', initiatedBy?, callId?}`:
  /// logs an unaccepted client-simulated incoming call in `CallLog` & chat.
  static const String callOutcome = '/api/calls/outcome';

  /// POST `{callId}`: stops the video publisher of a [callToken] call.
  static const String stopPublisher = '/api/calls/agora-publisher/stop';

  /// GET returns active free floating emojis configured in Admin (`{emojis: [...]}`).
  static const String callEmojis = '/api/calls/emojis';

  /// POST `{partnerId, reason, note?}`: reports a partner for admin review.
  /// `201 {report}`; `409` when this user already has an open report
  /// against that partner.
  static const String userReports = '/api/users/reports';

  /// GET `?page=1&limit=20`: paginated list of partners blocked by this user.
  static const String blockedPartners = '/api/users/blocks';

  /// POST (block) / DELETE (unblock), no body: idempotent.
  /// `200 {partnerId, blocked}`.
  static String blockPartner(String partnerId) =>
      '/api/users/blocks/${Uri.encodeComponent(partnerId)}';
}
