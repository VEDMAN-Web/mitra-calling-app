import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/gift_record.dart';
import '../../../data/repositories/partner_repository.dart';

part 'video_call_event.dart';
part 'video_call_state.dart';

class VideoCallBloc extends Bloc<VideoCallEvent, VideoCallState> {
  VideoCallBloc({
    required PartnerRepository repository,
    required String callerName,
    Duration tick = const Duration(seconds: 1),
  }) : _repository = repository,
       _callerName = callerName,
       _tick = tick,
       super(const VideoCallState()) {
    on<VideoCallStarted>(_onStarted);
    on<VideoCallTicked>(
      (e, emit) =>
          emit(state.copyWith(elapsedSeconds: state.elapsedSeconds + 1)),
    );
    on<VideoCallGiftReceived>(
      (e, emit) => emit(state.copyWith(lastGift: e.gift, showGiftBanner: true)),
    );
    on<VideoCallGiftsTapped>(
      (e, emit) => emit(
        state.copyWith(
          showGiftBanner: state.lastGift != null && !state.showGiftBanner,
        ),
      ),
    );
    on<VideoCallMuteToggled>(
      (e, emit) => emit(state.copyWith(isMuted: !state.isMuted)),
    );
    on<VideoCallCameraToggled>(
      (e, emit) => emit(state.copyWith(isCameraOn: !state.isCameraOn)),
    );
    on<VideoCallEnded>((e, emit) {
      _cancelSubscriptions();
      emit(state.copyWith(hasEnded: true));
    });
  }

  final PartnerRepository _repository;
  final String _callerName;
  final Duration _tick;
  StreamSubscription<void>? _timer;
  StreamSubscription<GiftRecord>? _gifts;

  void _onStarted(VideoCallStarted event, Emitter<VideoCallState> emit) {
    _cancelSubscriptions();
    _timer = Stream<void>.periodic(_tick)
        .listen((_) => add(const VideoCallTicked()));
    _gifts = _repository
        .liveCallGifts(_callerName)
        .listen((g) => add(VideoCallGiftReceived(g)));
  }

  void _cancelSubscriptions() {
    _timer?.cancel();
    _gifts?.cancel();
    _timer = null;
    _gifts = null;
  }

  @override
  Future<void> close() {
    _cancelSubscriptions();
    return super.close();
  }
}
