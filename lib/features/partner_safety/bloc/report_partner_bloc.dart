import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/report_reason.dart';
import '../../../data/repositories/safety_repository.dart';

part 'report_partner_event.dart';
part 'report_partner_state.dart';

/// Reports one partner (`POST /api/users/reports`) through
/// [SafetyRepository]. One request at a time: a submit while it is already
/// loading or has already succeeded is ignored.
class ReportPartnerBloc extends Bloc<ReportPartnerEvent, ReportPartnerState> {
  ReportPartnerBloc({
    required this.partnerId,
    required SafetyRepository repository,
  }) : _repository = repository,
       super(const ReportPartnerState()) {
    on<ReportReasonSelected>(
      (event, emit) => emit(
        state.copyWith(
          reason: event.reason,
          // The custom-reason field only applies to "Other"; drop whatever
          // was typed if the user picks a different reason.
          note: event.reason == ReportReason.other ? state.note : '',
        ),
      ),
    );
    on<ReportNoteChanged>((event, emit) {
      // Only "Other" has a custom-reason field; ignore stray edits for
      // any other reason.
      if (state.reason != ReportReason.other) return;
      emit(state.copyWith(note: event.note));
    });
    on<ReportSubmitted>(_onSubmitted);
  }

  final String partnerId;
  final SafetyRepository _repository;

  Future<void> _onSubmitted(
    ReportSubmitted event,
    Emitter<ReportPartnerState> emit,
  ) async {
    final reason = state.reason;
    if (reason == null ||
        state.status == ReportPartnerStatus.loading ||
        state.status == ReportPartnerStatus.success ||
        // Other requires a non-blank custom reason.
        (reason == ReportReason.other && state.note.trim().isEmpty)) {
      return;
    }
    emit(state.copyWith(status: ReportPartnerStatus.loading));
    try {
      await _repository.reportPartner(
        partnerId: partnerId,
        reason: reason,
        note: state.note,
      );
      emit(state.copyWith(status: ReportPartnerStatus.success));
    } catch (e) {
      if (e is ApiException && e.statusCode == 409) {
        emit(
          state.copyWith(
            status: ReportPartnerStatus.alreadyReported,
            errorMessage: e.message,
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          status: ReportPartnerStatus.failure,
          errorMessage: e is ApiException
              ? e.message
              : AppStrings.reportPartnerFailed,
        ),
      );
    }
  }
}
