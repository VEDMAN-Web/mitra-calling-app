part of 'splash_bloc.dart';

enum SplashStatus { initial, completed }

class SplashState extends Equatable {
  const SplashState({this.status = SplashStatus.initial});

  final SplashStatus status;

  @override
  List<Object?> get props => [status];
}
