import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/paginated_list.dart';
import '../../../data/models/partner_user.dart';
import '../../../data/repositories/partner_repository.dart';

part 'users_event.dart';
part 'users_state.dart';

/// Users the partner can call (Users tab grid).
class UsersBloc extends Bloc<UsersEvent, UsersState> {
  UsersBloc({required this._repository}) : super(const UsersState()) {
    on<UsersStarted>(_onStarted);
    on<UsersMoreRequested>(_onMore);
  }

  final PartnerRepository _repository;

  Future<void> _onStarted(
    UsersStarted event,
    Emitter<UsersState> emit,
  ) async {
    if (state.isRefreshing) return;
    emit(state.copyWith(isRefreshing: true, error: null));
    try {
      final page = await _repository.fetchUsers(limit: ApiConfig.pageSize);
      emit(
        state.copyWith(
          isRefreshing: false,
          users: state.users.withPage(page, reset: true),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(isRefreshing: false, error: ApiException.messageOf(e)),
      );
    }
  }

  Future<void> _onMore(
    UsersMoreRequested event,
    Emitter<UsersState> emit,
  ) async {
    if (state.isRefreshing || !state.users.canLoadMore) return;
    emit(state.copyWith(users: state.users.loadingMore(true)));
    try {
      final page = await _repository.fetchUsers(
        page: state.users.nextPage,
        limit: ApiConfig.pageSize,
      );
      emit(state.copyWith(users: state.users.withPage(page)));
    } catch (_) {
      emit(state.copyWith(users: state.users.loadingMore(false)));
    }
  }
}
