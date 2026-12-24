/// Central API configuration.
///
/// Override the base URL per build with
/// `--dart-define=API_BASE_URL=https://example.com/api`.
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
     defaultValue: 'https://143-244-141-17.sslip.io/api',
   // defaultValue: 'https://rm8gcwsk-5000.inc1.devtunnels.ms/api',
    //defaultValue: 'https://f0mttnpf-5000.inc1.devtunnels.ms/api',
  );

  /// Socket.IO server (same host as the API, without `/api`). Override with
  /// `--dart-define=SOCKET_URL=https://example.com`.
  static const String socketUrl = String.fromEnvironment(
    'SOCKET_URL',
     defaultValue: 'https://143-244-141-17.sslip.io/'
   // defaultValue: 'https://rm8gcwsk-5000.inc1.devtunnels.ms/',
   // defaultValue: 'https://f0mttnpf-5000.inc1.devtunnels.ms/',
  );

  /// Agora project App ID. Not secret, and the backend doesn't serve it, so
  /// it ships with the build. Override with `--dart-define=AGORA_APP_ID=…`.
  static const String agoraAppId = String.fromEnvironment(
    'AGORA_APP_ID',
    defaultValue: 'fa73773f29f541fca5eb60784e228236',
  );

  /// OneSignal App ID for chat push notifications. Not secret, so it ships
  /// with the build. Override with `--dart-define=ONESIGNAL_APP_ID=…`.
  static const String oneSignalAppId = String.fromEnvironment(
    'ONESIGNAL_APP_ID',
    defaultValue: 'c7f660ff-d530-4af7-a5dd-715c3e4d95f0',
  );

  /// How long to wait for the server to acknowledge an emitted event.
  static const Duration socketAckTimeout = Duration(seconds: 15);

  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 60);

  /// Upload timeouts include the server's 18+ moderation check (~2–3s per
  /// photo, ~15–25s per video, and ~3x that for `/partners/me/videos`).
  static const Duration photoUploadTimeout = Duration(seconds: 120);
  static const Duration videoUploadTimeout = Duration(minutes: 5);
  static const Duration multiVideoUploadTimeout = Duration(minutes: 6);

  /// Default page size for paginated lists.
  static const int pageSize = 20;

  /// The chats endpoint defaults to 10 per page.
  static const int chatsPageSize = 10;
}
