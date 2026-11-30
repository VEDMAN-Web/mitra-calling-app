import 'package:image_picker/image_picker.dart';

/// Opens the device gallery. Wrapped so tests can fake it.
class ImagePickerService {
  ImagePickerService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Returns the picked image's file path, or null if the user cancelled.
  Future<String?> pickFromGallery() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1080,
      maxHeight: 1080,
      imageQuality: 85,
    );
    return file?.path;
  }
}
