part of 'upload_id_bloc.dart';

enum UploadIdStatus { editing, submitted }

class UploadIdState extends Equatable {
  const UploadIdState({
    this.selected = IdDocumentType.aadhaar,
    this.documentPath,
    this.status = UploadIdStatus.editing,
  });

  final IdDocumentType selected;

  /// Local path of the ID photo.
  final String? documentPath;
  final UploadIdStatus status;

  bool get hasDocument => documentPath != null;

  UploadIdState copyWith({
    IdDocumentType? selected,
    String? documentPath,
    UploadIdStatus? status,
  }) => UploadIdState(
    selected: selected ?? this.selected,
    documentPath: documentPath ?? this.documentPath,
    status: status ?? this.status,
  );

  @override
  List<Object?> get props => [selected, documentPath, status];
}
