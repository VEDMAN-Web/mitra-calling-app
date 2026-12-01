part of 'selfie_bloc.dart';

sealed class SelfieEvent extends Equatable {
  const SelfieEvent();

  @override
  List<Object?> get props => [];
}

/// A selfie was captured; it is submitted right away.
class SelfieTaken extends SelfieEvent {
  const SelfieTaken(this.path);
  final String path;

  @override
  List<Object?> get props => [path];
}
