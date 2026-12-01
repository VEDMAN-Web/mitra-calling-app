import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/repositories/partner_repository.dart';

part 'selfie_event.dart';
part 'selfie_state.dart';

class SelfieBloc extends Bloc<SelfieEvent, SelfieState> {
  SelfieBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const SelfieState()) {
    on<SelfieCaptureRequested>(_onCapture);
  }

  final PartnerRepository _repository;

  Future<void> _onCapture(
    SelfieCaptureRequested event,
    Emitter<SelfieState> emit,
  ) async {
    if (state.status == SelfieStatus.submitting) return;
    emit(const SelfieState(status: SelfieStatus.submitting));
    try {
      await _repository.submitSelfie();
      emit(const SelfieState(status: SelfieStatus.submitted));
    } catch (_) {
      emit(const SelfieState(status: SelfieStatus.failure));
    }
  }
}
