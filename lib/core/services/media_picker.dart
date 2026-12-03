import 'package:image_picker/image_picker.dart';

/// Picks photos for the avatar, ID document and selfie. Wrapped so tests
/// can swap in a fake.
class MediaPicker {
  MediaPicker([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Returns the picked file's path, or null if the partner cancelled.
  Future<String?> pickImage({
    bool fromCamera = false,
    bool frontCamera = false,
  }) async {
    final file = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: frontCamera
          ? CameraDevice.front
          : CameraDevice.rear,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    return file?.path;
  }

  /// Picks one video from the gallery. Returns null if cancelled.
  Future<String?> pickVideo() async {
    final file = await _picker.pickVideo(source: ImageSource.gallery);
    return file?.path;
  }

  /// Picks several photos from the gallery at once (up to [limit]).
  Future<List<String>> pickMultiImage({int? limit}) async {
    final files = await _picker.pickMultiImage(
      limit: limit,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    return [for (final f in files) f.path];
  }
}
