import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/safety_repository.dart';

part 'block_partner_event.dart';
part 'block_partner_state.dart';

/// Blocks one partner (`POST /api/users/blocks/{partnerId}`) through
/// [SafetyRepository]. One request at a time: a tap while it is already
/// loading or has already succeeded is ignored.
class BlockPartnerBloc extends Bloc<BlockPartnerEvent, BlockPartnerState> {
  BlockPartnerBloc({
    required this.partnerId,
    required SafetyRepository repository,
  }) : _repository = repository,
       super(const BlockPartnerState()) {
    on<BlockPartnerRequested>(_onRequested);
  }

  final String partnerId;
  final SafetyRepository _repository;

  Future<void> _onRequested(
    BlockPartnerRequested event,
    Emitter<BlockPartnerState> emit,
  ) async {
    if (state.status == BlockPartnerStatus.loading ||
        state.status == BlockPartnerStatus.success) {
      return;
    }
    emit(const BlockPartnerState(status: BlockPartnerStatus.loading));
    try {
      await _repository.blockPartner(partnerId);
      emit(const BlockPartnerState(status: BlockPartnerStatus.success));
    } catch (e) {
      emit(
        BlockPartnerState(
          status: BlockPartnerStatus.failure,
          errorMessage: e is ApiException
              ? e.message
              : AppStrings.blockPartnerFailed,
        ),
      );
    }
  }
}
