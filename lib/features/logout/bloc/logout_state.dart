part of 'logout_bloc.dart';

enum LogoutStatus { initial, loading, success, failure }

class LogoutState extends Equatable {
  const LogoutState({this.status = LogoutStatus.initial, this.errorMessage});

  final LogoutStatus status;

  /// Why the last attempt failed (shown in the dialog).
  final String? errorMessage;

  bool get isLoading => status == LogoutStatus.loading;

  @override
  List<Object?> get props => [status, errorMessage];
}
