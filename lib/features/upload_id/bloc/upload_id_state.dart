part of 'upload_id_bloc.dart';

enum UploadIdStatus { editing, submitting, submitted, failure }

class UploadIdState extends Equatable {
  const UploadIdState({
    this.selected = IdDocumentType.aadhaar,
    this.hasDocument = false,
    this.status = UploadIdStatus.editing,
  });

  final IdDocumentType selected;
  final bool hasDocument;
  final UploadIdStatus status;

  UploadIdState copyWith({
    IdDocumentType? selected,
    bool? hasDocument,
    UploadIdStatus? status,
  }) => UploadIdState(
    selected: selected ?? this.selected,
    hasDocument: hasDocument ?? this.hasDocument,
    status: status ?? this.status,
  );

  @override
  List<Object?> get props => [selected, hasDocument, status];
}
