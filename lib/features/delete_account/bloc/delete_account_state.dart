part of 'delete_account_bloc.dart';

enum DeleteAccountStatus { initial, loading, success, failure }

class DeleteAccountState extends Equatable {
  const DeleteAccountState({
    this.status = DeleteAccountStatus.initial,
    this.errorMessage,
  });

  final DeleteAccountStatus status;

  /// Why the last attempt failed (shown in the dialog).
  final String? errorMessage;

  bool get isLoading => status == DeleteAccountStatus.loading;

  @override
  List<Object?> get props => [status, errorMessage];
}
