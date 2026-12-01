import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/repositories/chat_repository.dart';

part 'chat_details_event.dart';
part 'chat_details_state.dart';

class ChatDetailsBloc extends Bloc<ChatDetailsEvent, ChatDetailsState> {
  ChatDetailsBloc({
    required ChatRepository repository,
    required ChatPreview chat,
    DateTime Function()? clock,
  }) : _repository = repository,
       _chat = chat,
       _clock = clock ?? DateTime.now,
       super(ChatDetailsState(hasCallRequest: chat.isCallRequest)) {
    on<ChatDetailsStarted>(_onStarted);
    on<ChatMessageSent>(_onSent);
    on<ChatCallRequestDeferred>(
      (e, emit) => emit(state.copyWith(hasCallRequest: false)),
    );
    on<ChatCallRequestAccepted>(
      (e, emit) => emit(
        state.copyWith(
          hasCallRequest: false,
          acceptedCalls: state.acceptedCalls + 1,
        ),
      ),
    );
  }

  final ChatRepository _repository;
  final ChatPreview _chat;
  final DateTime Function() _clock;

  Future<void> _onStarted(
    ChatDetailsStarted event,
    Emitter<ChatDetailsState> emit,
  ) async {
    final messages = await _repository.fetchMessages(_chat.id);
    emit(state.copyWith(messages: messages, isLoading: false));
  }

  Future<void> _onSent(
    ChatMessageSent event,
    Emitter<ChatDetailsState> emit,
  ) async {
    final text = event.text.trim();
    if (text.isEmpty) return;
    final message = await _repository.sendMessage(
      _chat.id,
      text,
      Formatters.time(_clock()),
    );
    emit(state.copyWith(messages: [...state.messages, message]));
  }
}
