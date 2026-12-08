part of 'users_bloc.dart';

sealed class UsersEvent extends Equatable {
  const UsersEvent();

  @override
  List<Object?> get props => [];
}

/// Loads (or refreshes) the first page.
class UsersStarted extends UsersEvent {
  const UsersStarted();
}

class UsersMoreRequested extends UsersEvent {
  const UsersMoreRequested();
}
