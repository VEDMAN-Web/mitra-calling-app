/// Partner API paths, relative to [ApiConfig.baseUrl].
class ApiEndpoints {
  ApiEndpoints._();

  // Partner Auth
  static const String emailOtpRequest = '/partners/auth/email/otp/request';
  static const String emailOtpResend = '/partners/auth/email/otp/resend';
  static const String emailOtpVerify = '/partners/auth/email/otp/verify';
  static const String logout = '/partners/auth/logout';

  // Partner Profile
  static const String me = '/partners/me';
  static const String previewVideo = '/partners/me/preview-video';
  static const String videos = '/partners/me/videos';
  static String videoAt(int index) => '/partners/me/videos/$index';
  static const String uploadLimits = '/partners/upload-limits';
  static const String assets = '/partners/me/assets';
  static const String reels = '/partners/me/reels';
  static const String verification = '/partners/verification';
  static const String availability = '/partners/availability';
  static const String dashboard = '/partners/dashboard';
  static const String payout = '/partners/payout';
  static const String giftsSummary = '/partners/gifts/summary';
  static const String gifts = '/partners/gifts';

  // Partner Safety
  static const String blocks = '/partners/blocks';
  static String block(String userId) => '/partners/blocks/$userId';
  static const String reports = '/partners/reports';

  // Partner Wallet
  static const String wallet = '/partners/wallet';
  static const String walletTransactions = '/partners/wallet/transactions';
  static const String payoutAccount = '/partners/payout-account';
  static const String withdrawals = '/partners/withdrawals';

  // Partner Calls
  static const String callHistory = '/partners/calls/history';
  static const String callEmojis = '/partners/calls/emojis';

  // Partner Users (callable users grid)
  static const String users = '/partners/users';

  // Partner Chats
  static const String chats = '/partners/chats';
  static String chatMessages(String conversationId) =>
      '/partners/chats/$conversationId/messages';

  /// Sends one image (`multipart/form-data`, field `image`).
  static String chatImage(String conversationId) =>
      '/partners/chats/$conversationId/messages/image';
}
