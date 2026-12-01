import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/id_document_type.dart';

part 'upload_id_event.dart';
part 'upload_id_state.dart';

/// Collects the ID type and photo. Both are sent together with the selfie
/// in one `POST /partners/verification`, so nothing is uploaded here.
class UploadIdBloc extends Bloc<UploadIdEvent, UploadIdState> {
  UploadIdBloc() : super(const UploadIdState()) {
    on<UploadIdTypeSelected>(
      (e, emit) => emit(
        state.copyWith(selected: e.type, status: UploadIdStatus.editing),
      ),
    );
    on<UploadIdDocumentPicked>(
      (e, emit) => emit(
        state.copyWith(documentPath: e.path, status: UploadIdStatus.editing),
      ),
    );
    on<UploadIdSubmitted>((e, emit) {
      if (!state.hasDocument) return;
      emit(state.copyWith(status: UploadIdStatus.submitted));
      // Back from the selfie step lets the partner continue again.
      emit(state.copyWith(status: UploadIdStatus.editing));
    });
  }
}
