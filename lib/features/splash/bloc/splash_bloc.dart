import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/repositories/auth_repository.dart';

part 'splash_event.dart';
part 'splash_state.dart';

class SplashBloc extends Bloc<SplashEvent, SplashState> {
  SplashBloc({required AuthRepository authRepository})
    : _authRepository = authRepository,
      super(const SplashState()) {
    on<SplashStarted>((event, emit) async {
      // Show the logo and, meanwhile, look for a saved login.
      final results = await Future.wait([
        _authRepository.hasSavedSession(),
        Future<void>.delayed(const Duration(seconds: 3)),
      ]);
      emit(
        SplashState(
          status: SplashStatus.completed,
          isLoggedIn: results.first as bool,
        ),
      );
    });
  }

  final AuthRepository _authRepository;
}
