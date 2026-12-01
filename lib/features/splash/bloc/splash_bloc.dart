import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/partner_repository.dart';

part 'splash_event.dart';
part 'splash_state.dart';

/// Shows the splash, restores any saved session and picks the first screen.
class SplashBloc extends Bloc<SplashEvent, SplashState> {
  SplashBloc({
    required this._displayDuration,
    required AuthRepository authRepository,
    required PartnerRepository partnerRepository,
  }) : _auth = authRepository,
       _partners = partnerRepository,
       super(const SplashState()) {
    on<SplashStarted>((event, emit) async {
      final results = await Future.wait([
        _resolveRoute(),
        Future<void>.delayed(_displayDuration).then((_) => ''),
      ]);
      emit(SplashState(status: SplashStatus.completed, nextRoute: results[0]));
    });
  }

  final Duration _displayDuration;
  final AuthRepository _auth;
  final PartnerRepository _partners;

  Future<String> _resolveRoute() async {
    if (!_auth.isLoggedIn) return AppRoutes.login;
    try {
      return AppRoutes.forPartner(await _partners.fetchProfile());
    } on ApiException catch (e) {
      if (e.type == ApiErrorType.unauthorized) return AppRoutes.login;
      // Offline or server trouble: continue with the last known profile.
      final cached = _auth.cachedPartner;
      return cached == null ? AppRoutes.home : AppRoutes.forPartner(cached);
    }
  }
}
