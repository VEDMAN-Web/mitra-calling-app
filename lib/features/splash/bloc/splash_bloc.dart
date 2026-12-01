import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'splash_event.dart';
part 'splash_state.dart';

class SplashBloc extends Bloc<SplashEvent, SplashState> {
  SplashBloc({required Duration displayDuration})
    : _displayDuration = displayDuration,
      super(const SplashState()) {
    on<SplashStarted>((event, emit) async {
      await Future<void>.delayed(_displayDuration);
      emit(const SplashState(status: SplashStatus.completed));
    });
  }

  final Duration _displayDuration;
}
