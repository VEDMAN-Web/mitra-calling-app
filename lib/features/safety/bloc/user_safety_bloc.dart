import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/blocked_user.dart';
import '../../../data/repositories/partner_repository.dart';

sealed class UserSafetyEvent extends Equatable {
  const UserSafetyEvent();

  @override
  List<Object?> get props => [];
}

/// `POST /partners/reports`.
class UserReported extends UserSafetyEvent {
  const UserReported({
    required this.userId,
    required this.reason,
    this.note = '',
  });

  final String userId;
  final ReportReason reason;
  final String note;

  @override
  List<Object?> get props => [userId, reason, note];
}

/// `POST /partners/blocks/{userId}`.
class UserBlocked extends UserSafetyEvent {
  const UserBlocked(this.userId);

  final String userId;

  @override
  List<Object?> get props => [userId];
}

enum UserSafetyStatus { idle, submitting, reported, blocked, failure }

class UserSafetyState extends Equatable {
  const UserSafetyState({this.status = UserSafetyStatus.idle, this.error});

  final UserSafetyStatus status;
  final String? error;

  bool get isSubmitting => status == UserSafetyStatus.submitting;

  @override
  List<Object?> get props => [status, error];
}

/// Report or block one user from a chat.
class UserSafetyBloc extends Bloc<UserSafetyEvent, UserSafetyState> {
  UserSafetyBloc({required this._repository}) : super(const UserSafetyState()) {
    on<UserReported>(_onReported);
    on<UserBlocked>(_onBlocked);
  }

  final PartnerRepository _repository;

  Future<void> _onReported(
    UserReported event,
    Emitter<UserSafetyState> emit,
  ) async {
    if (state.isSubmitting) return;
    emit(const UserSafetyState(status: UserSafetyStatus.submitting));
    try {
      await _repository.reportUser(
        userId: event.userId,
        reason: event.reason,
        note: event.note,
      );
      emit(const UserSafetyState(status: UserSafetyStatus.reported));
    } catch (e) {
      emit(
        UserSafetyState(
          status: UserSafetyStatus.failure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }

  Future<void> _onBlocked(
    UserBlocked event,
    Emitter<UserSafetyState> emit,
  ) async {
    if (state.isSubmitting) return;
    emit(const UserSafetyState(status: UserSafetyStatus.submitting));
    try {
      await _repository.blockUser(event.userId);
      emit(const UserSafetyState(status: UserSafetyStatus.blocked));
    } catch (e) {
      emit(
        UserSafetyState(
          status: UserSafetyStatus.failure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }
}
