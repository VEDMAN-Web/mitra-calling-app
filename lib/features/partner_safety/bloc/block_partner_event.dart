part of 'block_partner_bloc.dart';

sealed class BlockPartnerEvent extends Equatable {
  const BlockPartnerEvent();

  @override
  List<Object?> get props => [];
}

/// Blocking was confirmed in the dialog.
class BlockPartnerRequested extends BlockPartnerEvent {
  const BlockPartnerRequested();
}
