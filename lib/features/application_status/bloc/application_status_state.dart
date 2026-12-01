part of 'application_status_bloc.dart';

class ApplicationStatusState extends Equatable {
  const ApplicationStatusState({
    this.steps = const [],
    this.isLoading = true,
    this.status = VerificationStatus.inReview,
    this.error,
  });

  final List<ApplicationStep> steps;
  final bool isLoading;
  final VerificationStatus status;
  final String? error;

  @override
  List<Object?> get props => [steps, isLoading, status, error];
}
