part of 'application_status_bloc.dart';

class ApplicationStatusState extends Equatable {
  const ApplicationStatusState({this.steps = const [], this.isLoading = true});

  final List<ApplicationStep> steps;
  final bool isLoading;

  @override
  List<Object?> get props => [steps, isLoading];
}
