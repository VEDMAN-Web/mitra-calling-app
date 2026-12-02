import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_config.dart';

void main() {
  test(
    'resolveUrl never produces a double slash, whatever baseUrl ends in',
    () {
      final base = ApiConfig.baseUrl.endsWith('/')
          ? ApiConfig.baseUrl.substring(0, ApiConfig.baseUrl.length - 1)
          : ApiConfig.baseUrl;
      expect(ApiConfig.resolveUrl('/uploads/a.jpg'), '$base/uploads/a.jpg');
      expect(ApiConfig.resolveUrl('uploads/a.jpg'), '$base/uploads/a.jpg');
      expect(ApiConfig.resolveUrl('  /uploads/a.jpg '), '$base/uploads/a.jpg');
      expect(
        ApiConfig.resolveUrl('/uploads/a.jpg').replaceFirst('https://', ''),
        isNot(contains('//')),
      );
      expect(
        ApiConfig.resolveUrl('https://cdn.test/x.png'),
        'https://cdn.test/x.png',
      );
    },
  );
}
