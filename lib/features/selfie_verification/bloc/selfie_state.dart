part of 'selfie_bloc.dart';

enum SelfieStatus { preview, submitting, submitted, failure }

class SelfieState extends Equatable {
  const SelfieState({
    this.status = SelfieStatus.preview,
    this.selfiePath,
    this.error,
  });

  final SelfieStatus status;
  final String? selfiePath;
  final String? error;

  @override
  List<Object?> get props => [status, selfiePath, error];
}
