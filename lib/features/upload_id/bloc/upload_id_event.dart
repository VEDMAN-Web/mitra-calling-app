part of 'upload_id_bloc.dart';

sealed class UploadIdEvent extends Equatable {
  const UploadIdEvent();

  @override
  List<Object?> get props => [];
}

class UploadIdTypeSelected extends UploadIdEvent {
  const UploadIdTypeSelected(this.type);
  final IdDocumentType type;

  @override
  List<Object?> get props => [type];
}

/// The partner chose a photo of the document.
class UploadIdDocumentPicked extends UploadIdEvent {
  const UploadIdDocumentPicked(this.path);
  final String path;

  @override
  List<Object?> get props => [path];
}

class UploadIdSubmitted extends UploadIdEvent {
  const UploadIdSubmitted();
}
