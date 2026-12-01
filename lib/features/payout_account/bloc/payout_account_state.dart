part of 'payout_account_bloc.dart';

enum PayoutAccountStatus { editing, saving, saved, failure }

class PayoutAccountState extends Equatable {
  const PayoutAccountState({
    required this.input,
    this.status = PayoutAccountStatus.editing,
    this.error,
  });

  final PayoutAccountInput input;
  final PayoutAccountStatus status;
  final String? error;

  @override
  List<Object?> get props => [input, status, error];
}
