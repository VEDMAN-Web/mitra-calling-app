import 'package:permission_handler/permission_handler.dart';

/// Camera and microphone access for video calls.
class CallPermissions {
  const CallPermissions();

  /// Asks for both if needed. True when both are granted.
  Future<bool> request() async {
    final results = await [Permission.camera, Permission.microphone].request();
    return results.values.every((status) => status.isGranted);
  }
}
