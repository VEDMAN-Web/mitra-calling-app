part of 'block_partner_bloc.dart';

enum BlockPartnerStatus { initial, loading, success, failure }

class BlockPartnerState extends Equatable {
  const BlockPartnerState({
    this.status = BlockPartnerStatus.initial,
    this.errorMessage,
  });

  final BlockPartnerStatus status;

  /// Why the last attempt failed (shown in the dialog).
  final String? errorMessage;

  bool get isLoading => status == BlockPartnerStatus.loading;

  @override
  List<Object?> get props => [status, errorMessage];
}
