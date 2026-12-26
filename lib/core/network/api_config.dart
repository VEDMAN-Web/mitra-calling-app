/// Single place for API-wide configuration.
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = 'https://143-244-141-17.sslip.io/';
 // static const String baseUrl = 'https://rm8gcwsk-5000.inc1.devtunnels.ms/';
  //static const String baseUrl = 'https://f0mttnpf-5000.inc1.devtunnels.ms/';
  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration sendTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// Image uploads run the backend 18+ moderation check before replying, so
  /// allow at least 60 seconds for send + server processing.
  static const Duration uploadTimeout = Duration(seconds: 60);

  static const Map<String, String> defaultHeaders = {'accept': '*/*'};

  /// Turns a server path like `/uploads/a.jpg` into a full URL.
  /// Absolute `http(s)` URLs are returned unchanged.
  static String resolveUrl(String path) {
    final trimmed = path.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    // [baseUrl] may or may not end with a slash: never `//uploads`.
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return trimmed.startsWith('/') ? '$base$trimmed' : '$base/$trimmed';
  }
}
