part of 'incoming_call_bloc.dart';

sealed class IncomingCallEvent extends Equatable {
  const IncomingCallEvent();

  @override
  List<Object?> get props => [];
}

class IncomingCallAccepted extends IncomingCallEvent {
  const IncomingCallAccepted();
}

class IncomingCallDeclined extends IncomingCallEvent {
  const IncomingCallDeclined();
}
