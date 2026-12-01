part of 'incoming_call_bloc.dart';

enum IncomingCallStatus { ringing, accepted, declined }

class IncomingCallState extends Equatable {
  const IncomingCallState({this.status = IncomingCallStatus.ringing});

  final IncomingCallStatus status;

  @override
  List<Object?> get props => [status];
}
