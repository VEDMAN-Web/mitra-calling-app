import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/id_document_type.dart';
import '../../../data/repositories/partner_repository.dart';

part 'upload_id_event.dart';
part 'upload_id_state.dart';

class UploadIdBloc extends Bloc<UploadIdEvent, UploadIdState> {
  UploadIdBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const UploadIdState()) {
    on<UploadIdTypeSelected>(
      (e, emit) => emit(
        state.copyWith(selected: e.type, status: UploadIdStatus.editing),
      ),
    );
    on<UploadIdDocumentPicked>(
      (e, emit) => emit(
        state.copyWith(hasDocument: true, status: UploadIdStatus.editing),
      ),
    );
    on<UploadIdSubmitted>(_onSubmitted);
  }

  final PartnerRepository _repository;

  Future<void> _onSubmitted(
    UploadIdSubmitted event,
    Emitter<UploadIdState> emit,
  ) async {
    if (!state.hasDocument) return;
    emit(state.copyWith(status: UploadIdStatus.submitting));
    try {
      await _repository.submitIdDocument(state.selected);
      emit(state.copyWith(status: UploadIdStatus.submitted));
    } catch (_) {
      emit(state.copyWith(status: UploadIdStatus.failure));
    }
  }
}
