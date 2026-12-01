part of 'splash_bloc.dart';

enum SplashStatus { initial, completed }

class SplashState extends Equatable {
  const SplashState({
    this.status = SplashStatus.initial,
    this.nextRoute = AppRoutes.login,
  });

  final SplashStatus status;

  /// Login when signed out, otherwise based on verification status.
  final String nextRoute;

  @override
  List<Object?> get props => [status, nextRoute];
}
