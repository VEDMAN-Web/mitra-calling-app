part of 'delete_account_bloc.dart';

sealed class DeleteAccountEvent extends Equatable {
  const DeleteAccountEvent();

  @override
  List<Object?> get props => [];
}

/// Deletion was confirmed in the dialog.
class DeleteAccountRequested extends DeleteAccountEvent {
  const DeleteAccountRequested();
}
