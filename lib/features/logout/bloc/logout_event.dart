part of 'logout_bloc.dart';

sealed class LogoutEvent extends Equatable {
  const LogoutEvent();

  @override
  List<Object?> get props => [];
}

/// Logout was confirmed in the dialog.
class LogoutRequested extends LogoutEvent {
  const LogoutRequested();
}
