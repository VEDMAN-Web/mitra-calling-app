part of 'selfie_bloc.dart';

sealed class SelfieEvent extends Equatable {
  const SelfieEvent();

  @override
  List<Object?> get props => [];
}

/// Shutter tapped.
class SelfieCaptureRequested extends SelfieEvent {
  const SelfieCaptureRequested();
}
