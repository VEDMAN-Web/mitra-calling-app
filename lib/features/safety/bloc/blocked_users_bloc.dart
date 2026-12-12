import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/blocked_user.dart';
import '../../../data/repositories/partner_repository.dart';

sealed class BlockedUsersEvent extends Equatable {
  const BlockedUsersEvent();

  @override
  List<Object?> get props => [];
}

/// Loads (or reloads) `GET /partners/blocks`.
class BlockedUsersStarted extends BlockedUsersEvent {
  const BlockedUsersStarted();
}

/// `DELETE /partners/blocks/{userId}`.
class BlockedUserUnblocked extends BlockedUsersEvent {
  const BlockedUserUnblocked(this.userId);

  final String userId;

  @override
  List<Object?> get props => [userId];
}

enum BlockedUsersStatus { loading, ready, failure }

class BlockedUsersState extends Equatable {
  const BlockedUsersState({
    this.status = BlockedUsersStatus.loading,
    this.users = const [],
    this.error,
    this.busyUserId,
    this.notice,
    this.noticeId = 0,
    this.noticeIsError = false,
  });

  final BlockedUsersStatus status;
  final List<BlockedUser> users;

  /// Why the list failed to load.
  final String? error;

  /// The user whose unblock request is running.
  final String? busyUserId;

  /// One-shot message for a snackbar; [noticeId] changes with each one.
  final String? notice;
  final int noticeId;
  final bool noticeIsError;

  BlockedUsersState copyWith({
    BlockedUsersStatus? status,
    List<BlockedUser>? users,
    Object? error = _keep,
    Object? busyUserId = _keep,
    String? notice,
    bool? noticeIsError,
  }) => BlockedUsersState(
    status: status ?? this.status,
    users: users ?? this.users,
    error: identical(error, _keep) ? this.error : error as String?,
    busyUserId: identical(busyUserId, _keep)
        ? this.busyUserId
        : busyUserId as String?,
    notice: notice ?? this.notice,
    noticeId: notice == null ? noticeId : noticeId + 1,
    noticeIsError: noticeIsError ?? this.noticeIsError,
  );

  static const Object _keep = Object();

  @override
  List<Object?> get props => [
    status,
    users,
    error,
    busyUserId,
    notice,
    noticeId,
    noticeIsError,
  ];
}

class BlockedUsersBloc extends Bloc<BlockedUsersEvent, BlockedUsersState> {
  BlockedUsersBloc({required this._repository})
    : super(const BlockedUsersState()) {
    on<BlockedUsersStarted>(_onStarted);
    on<BlockedUserUnblocked>(_onUnblocked);
  }

  final PartnerRepository _repository;

  Future<void> _onStarted(
    BlockedUsersStarted event,
    Emitter<BlockedUsersState> emit,
  ) async {
    // Keep what is on screen while a refresh runs.
    if (state.users.isEmpty) {
      emit(state.copyWith(status: BlockedUsersStatus.loading, error: null));
    }
    try {
      final users = await _repository.fetchBlockedUsers();
      emit(
        state.copyWith(
          status: BlockedUsersStatus.ready,
          users: users,
          error: null,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: state.users.isEmpty
              ? BlockedUsersStatus.failure
              : BlockedUsersStatus.ready,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }

  Future<void> _onUnblocked(
    BlockedUserUnblocked event,
    Emitter<BlockedUsersState> emit,
  ) async {
    if (state.busyUserId != null) return;
    emit(state.copyWith(busyUserId: event.userId));
    try {
      await _repository.unblockUser(event.userId);
      emit(
        state.copyWith(
          users: [
            for (final u in state.users)
              if (u.id != event.userId) u,
          ],
          busyUserId: null,
          notice: 'User unblocked',
          noticeIsError: false,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          busyUserId: null,
          notice: ApiException.messageOf(e),
          noticeIsError: true,
        ),
      );
    }
  }
}
