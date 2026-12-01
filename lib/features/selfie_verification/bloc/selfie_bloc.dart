import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../data/repositories/partner_repository.dart';

part 'selfie_event.dart';
part 'selfie_state.dart';

/// Takes the selfie and submits it with the ID from the previous step.
class SelfieBloc extends Bloc<SelfieEvent, SelfieState> {
  SelfieBloc({required this._repository, this._args})
    : super(const SelfieState()) {
    on<SelfieTaken>(_onTaken);
  }

  final PartnerRepository _repository;
  final SelfieArgs? _args;

  Future<void> _onTaken(SelfieTaken event, Emitter<SelfieState> emit) async {
    if (state.status == SelfieStatus.submitting) return;
    final args = _args;
    if (args == null) {
      emit(
        SelfieState(
          status: SelfieStatus.failure,
          selfiePath: event.path,
          error: AppStrings.missingIdDocument,
        ),
      );
      return;
    }
    emit(SelfieState(status: SelfieStatus.submitting, selfiePath: event.path));
    try {
      await _repository.submitVerification(
        idType: args.idType,
        idImagePath: args.idImagePath,
        selfieImagePath: event.path,
      );
      emit(SelfieState(status: SelfieStatus.submitted, selfiePath: event.path));
    } catch (e) {
      emit(
        SelfieState(
          status: SelfieStatus.failure,
          selfiePath: event.path,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }
}
