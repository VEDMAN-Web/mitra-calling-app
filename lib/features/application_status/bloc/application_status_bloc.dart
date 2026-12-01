import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/application_step.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'application_status_event.dart';
part 'application_status_state.dart';

class ApplicationStatusBloc
    extends Bloc<ApplicationStatusEvent, ApplicationStatusState> {
  ApplicationStatusBloc({required this._repository})
    : super(const ApplicationStatusState()) {
    on<ApplicationStatusStarted>((event, emit) async {
      emit(const ApplicationStatusState());
      try {
        final profile = await _repository.fetchProfile();
        emit(
          ApplicationStatusState(
            isLoading: false,
            status: profile.verificationStatus,
            steps: stepsFor(profile),
          ),
        );
      } catch (e) {
        emit(
          ApplicationStatusState(
            isLoading: false,
            error: ApiException.messageOf(e),
          ),
        );
      }
    });
  }

  final PartnerRepository _repository;

  static List<ApplicationStep> stepsFor(PartnerProfile profile) {
    final status = profile.verificationStatus;
    return [
      ApplicationStep(
        title: AppStrings.profileSubmitted,
        isDone: profile.displayName.trim().isNotEmpty,
      ),
      ApplicationStep(
        title: AppStrings.documentsUploaded,
        isDone:
            status == VerificationStatus.inReview ||
            status == VerificationStatus.approved,
      ),
      ApplicationStep(
        title: AppStrings.underReview,
        isDone: status == VerificationStatus.approved,
      ),
    ];
  }
}
