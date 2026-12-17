part of 'payout_account_bloc.dart';

enum PayoutAccountStatus { editing, saving, saved, failure }

class PayoutAccountState extends Equatable {
  const PayoutAccountState({
    required this.input,
    this.account,
    this.isLoading = false,
    this.isEditingForm = true,
    this.didSave = false,
    this.status = PayoutAccountStatus.editing,
    this.error,
    this.loadError,
    this.notice,
    this.noticeIsError = false,
    this.noticeId = 0,
  });

  final PayoutAccount? account;
  final PayoutAccountInput input;
  final bool isLoading;
  final bool isEditingForm;
  final bool didSave;
  final PayoutAccountStatus status;
  final String? error;
  final String? loadError;
  final String? notice;
  final bool noticeIsError;
  final int noticeId;

  static const Object _keep = Object();

  PayoutAccountState copyWith({
    Object? account = _keep,
    PayoutAccountInput? input,
    bool? isLoading,
    bool? isEditingForm,
    bool? didSave,
    PayoutAccountStatus? status,
    Object? error = _keep,
    Object? loadError = _keep,
    String? notice,
    bool? noticeIsError,
    int? noticeId,
  }) => PayoutAccountState(
    account: identical(account, _keep) ? this.account : account as PayoutAccount?,
    input: input ?? this.input,
    isLoading: isLoading ?? this.isLoading,
    isEditingForm: isEditingForm ?? this.isEditingForm,
    didSave: didSave ?? this.didSave,
    status: status ?? this.status,
    error: identical(error, _keep) ? this.error : error as String?,
    loadError: identical(loadError, _keep)
        ? this.loadError
        : loadError as String?,
    notice: notice ?? this.notice,
    noticeIsError: noticeIsError ?? this.noticeIsError,
    noticeId: noticeId ?? this.noticeId,
  );

  @override
  List<Object?> get props => [
    account,
    input,
    isLoading,
    isEditingForm,
    didSave,
    status,
    error,
    loadError,
    notice,
    noticeIsError,
    noticeId,
  ];
}
