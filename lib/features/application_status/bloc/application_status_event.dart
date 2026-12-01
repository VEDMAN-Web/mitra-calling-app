part of 'application_status_bloc.dart';

sealed class ApplicationStatusEvent extends Equatable {
  const ApplicationStatusEvent();

  @override
  List<Object?> get props => [];
}

class ApplicationStatusStarted extends ApplicationStatusEvent {
  const ApplicationStatusStarted();
}
