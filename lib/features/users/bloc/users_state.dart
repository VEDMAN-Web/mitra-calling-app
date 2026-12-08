part of 'users_bloc.dart';

class UsersState extends Equatable {
  const UsersState({
    this.users = const PagedItems<PartnerUser>(),
    this.isRefreshing = false,
    this.error,
  });

  final PagedItems<PartnerUser> users;
  final bool isRefreshing;
  final String? error;

  bool get isLoading => isRefreshing && users.page == 0;

  UsersState copyWith({
    PagedItems<PartnerUser>? users,
    bool? isRefreshing,
    String? error,
  }) => UsersState(
    users: users ?? this.users,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    error: error,
  );

  @override
  List<Object?> get props => [users, isRefreshing, error];
}
