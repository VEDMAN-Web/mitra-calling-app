import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'incoming_call_event.dart';
part 'incoming_call_state.dart';

class IncomingCallBloc extends Bloc<IncomingCallEvent, IncomingCallState> {
  IncomingCallBloc() : super(const IncomingCallState()) {
    on<IncomingCallAccepted>(
      (e, emit) =>
          emit(const IncomingCallState(status: IncomingCallStatus.accepted)),
    );
    on<IncomingCallDeclined>(
      (e, emit) =>
          emit(const IncomingCallState(status: IncomingCallStatus.declined)),
    );
  }
}
