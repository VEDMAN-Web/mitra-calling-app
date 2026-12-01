/// Single place for API-wide configuration.
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = 'https://rm8gcwsk-5000.inc1.devtunnels.ms';

  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration sendTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 30);

  static const Map<String, String> defaultHeaders = {'accept': '*/*'};

  /// Turns a server path like `/uploads/a.jpg` into a full URL.
  /// Absolute `http(s)` URLs are returned unchanged.
  static String resolveUrl(String path) {
    final trimmed = path.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return trimmed.startsWith('/') ? '$baseUrl$trimmed' : '$baseUrl/$trimmed';
  }
}
