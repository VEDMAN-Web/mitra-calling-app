import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/chat_models.dart';
import '../../../data/repositories/chat_repository.dart';

part 'chats_event.dart';
part 'chats_state.dart';

class ChatsBloc extends Bloc<ChatsEvent, ChatsState> {
  ChatsBloc({required ChatRepository repository})
    : _repository = repository,
      super(const ChatsState()) {
    on<ChatsStarted>(_onStarted);
    on<ChatsFilterSelected>(
      (e, emit) => emit(state.copyWith(filter: e.filter)),
    );
    on<ChatsSearchToggled>(
      (e, emit) =>
          emit(state.copyWith(isSearching: !state.isSearching, query: '')),
    );
    on<ChatsQueryChanged>((e, emit) => emit(state.copyWith(query: e.query)));
  }

  final ChatRepository _repository;

  Future<void> _onStarted(ChatsStarted event, Emitter<ChatsState> emit) async {
    final chats = await _repository.fetchChats();
    final counts = await _repository.fetchCounts();
    emit(
      state.copyWith(
        isLoading: false,
        chats: chats,
        counts: {
          ChatFilter.all: counts.all,
          ChatFilter.unread: counts.unread,
          ChatFilter.calls: counts.calls,
        },
      ),
    );
  }
}
