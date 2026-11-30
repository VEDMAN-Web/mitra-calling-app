part of 'splash_bloc.dart';

enum SplashStatus { initial, completed }

class SplashState extends Equatable {
  const SplashState({
    this.status = SplashStatus.initial,
    this.isLoggedIn = false,
  });

  final SplashStatus status;

  /// A valid saved login exists: skip Login and go to Home.
  final bool isLoggedIn;

  @override
  List<Object?> get props => [status, isLoggedIn];
}
