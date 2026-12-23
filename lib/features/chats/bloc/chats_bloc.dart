import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/services/sound_service.dart';
import '../../../data/models/call_record.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/models/paginated_list.dart';
import '../../../data/repositories/chat_repository.dart';

part 'chats_event.dart';
part 'chats_state.dart';

/// Conversations (All / Unread) and call history (Calls).
///
/// Lives as long as the signed-in home shell, so it also owns the realtime
/// connection: it connects on start and disconnects on close (logout or
/// session expiry).
class ChatsBloc extends Bloc<ChatsEvent, ChatsState> {
  ChatsBloc({
    required this._repository,
    SoundService soundService = const PlatformSoundService(),
  }) : _sound = soundService,
       super(const ChatsState()) {
    on<ChatsStarted>(_onStarted);
    on<_ChatsMessageReceived>(_onMessage);
    on<ChatsMoreRequested>(_onMore);
    on<ChatsFilterSelected>(
      (e, emit) => emit(state.copyWith(filter: e.filter)),
    );
    on<ChatsSearchToggled>(
      (e, emit) =>
          emit(state.copyWith(isSearching: !state.isSearching, query: '')),
    );
    on<ChatsQueryChanged>((e, emit) => emit(state.copyWith(query: e.query)));

    _repository.connect();
    _incoming = _repository.incomingMessages.listen(
      (m) => add(_ChatsMessageReceived(m)),
    );
    // Back online: reload so rows reflect anything missed while offline.
    _reconnected = _repository.reconnected.listen(
      (_) => add(const ChatsStarted()),
    );
  }

  final ChatRepository _repository;
  final SoundService _sound;
  late final StreamSubscription<IncomingChatMessage> _incoming;
  late final StreamSubscription<void> _reconnected;

  /// Updates the conversation's row and moves it to the top. Messages from
  /// the user count as unread unless that chat is open.
  Future<void> _onMessage(
    _ChatsMessageReceived event,
    Emitter<ChatsState> emit,
  ) async {
    final incoming = event.incoming;
    final message = incoming.message;
    if (!message.isMine &&
        !message.isCallLog &&
        _repository.openConversationId != incoming.conversationId) {
      unawaited(_sound.playNotificationTone());
    }
    final rows = state.chats.items;
    final index = rows.indexWhere((c) => c.id == incoming.conversationId);
    if (index == -1) {
      // A conversation that isn't loaded yet (e.g. a brand-new chat).
      add(const ChatsStarted());
      return;
    }
    final countUnread =
        !message.isMine &&
        _repository.openConversationId != incoming.conversationId;
    final updated = rows[index].withMessage(message, countUnread: countUnread);
    emit(
      state.copyWith(
        chats: state.chats.withItems([
          updated,
          for (var i = 0; i < rows.length; i++)
            if (i != index) rows[i],
        ]),
      ),
    );
    // A finished call also lands in call history.
    if (message.isCallLog) await _refreshCalls(emit);
  }

  Future<void> _refreshCalls(Emitter<ChatsState> emit) async {
    try {
      final page = await _repository.fetchCallHistory(
        limit: ApiConfig.pageSize,
      );
      emit(
        state.copyWith(
          calls: state.calls.withPage(page, reset: true),
          callsError: null,
        ),
      );
    } catch (_) {
      // The Calls tab keeps its current list.
    }
  }

  /// Loads (or refreshes) the first page of chats and calls.
  Future<void> _onStarted(ChatsStarted event, Emitter<ChatsState> emit) async {
    if (state.isRefreshing) return;
    emit(state.copyWith(isRefreshing: true, error: null, callsError: null));
    // Both run in parallel; a failed call history doesn't hide the chats.
    final chats = _attempt(
      _repository.fetchChats(limit: ApiConfig.chatsPageSize),
    );
    final calls = _attempt(
      _repository.fetchCallHistory(limit: ApiConfig.pageSize),
    );
    final (chatPage, chatError) = await chats;
    final (callPage, callError) = await calls;
    emit(
      state.copyWith(
        isRefreshing: false,
        chats: chatPage == null
            ? null
            : state.chats.withPage(chatPage, reset: true),
        calls: callPage == null
            ? null
            : state.calls.withPage(callPage, reset: true),
        error: chatError == null ? null : ApiException.messageOf(chatError),
        callsError: callError == null
            ? null
            : ApiException.messageOf(callError),
      ),
    );
  }

  static Future<(T?, Object?)> _attempt<T>(Future<T> future) async {
    try {
      return (await future, null);
    } catch (e) {
      return (null, e);
    }
  }

  Future<void> _onMore(
    ChatsMoreRequested event,
    Emitter<ChatsState> emit,
  ) async {
    if (state.isRefreshing) return;
    if (state.filter == ChatFilter.calls) {
      if (!state.calls.canLoadMore) return;
      emit(state.copyWith(calls: state.calls.loadingMore(true)));
      try {
        final page = await _repository.fetchCallHistory(
          page: state.calls.nextPage,
          limit: ApiConfig.pageSize,
        );
        emit(state.copyWith(calls: state.calls.withPage(page)));
      } catch (_) {
        emit(state.copyWith(calls: state.calls.loadingMore(false)));
      }
    } else {
      if (!state.chats.canLoadMore) return;
      emit(state.copyWith(chats: state.chats.loadingMore(true)));
      try {
        final page = await _repository.fetchChats(
          page: state.chats.nextPage,
          limit: ApiConfig.chatsPageSize,
        );
        emit(state.copyWith(chats: state.chats.withPage(page)));
      } catch (_) {
        emit(state.copyWith(chats: state.chats.loadingMore(false)));
      }
    }
  }

  @override
  Future<void> close() async {
    // Release first, synchronously, so the socket closes as soon as the
    // shell goes away (logout, session expiry).
    _repository.disconnect();
    await _incoming.cancel();
    await _reconnected.cancel();
    return super.close();
  }
}
