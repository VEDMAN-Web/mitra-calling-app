import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/application_step.dart';
import '../../../data/repositories/partner_repository.dart';

part 'application_status_event.dart';
part 'application_status_state.dart';

class ApplicationStatusBloc
    extends Bloc<ApplicationStatusEvent, ApplicationStatusState> {
  ApplicationStatusBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const ApplicationStatusState()) {
    on<ApplicationStatusStarted>((event, emit) async {
      final steps = await _repository.fetchApplicationSteps();
      emit(ApplicationStatusState(steps: steps, isLoading: false));
    });
  }

  final PartnerRepository _repository;
}
