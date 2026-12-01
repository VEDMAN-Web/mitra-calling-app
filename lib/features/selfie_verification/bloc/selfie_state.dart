part of 'selfie_bloc.dart';

enum SelfieStatus { preview, submitting, submitted, failure }

class SelfieState extends Equatable {
  const SelfieState({this.status = SelfieStatus.preview});

  final SelfieStatus status;

  @override
  List<Object?> get props => [status];
}
