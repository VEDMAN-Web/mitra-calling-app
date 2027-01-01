import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/chat_preview.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/safety_repository.dart';

part 'chats_event.dart';
part 'chats_state.dart';

/// Loads the chat list from `GET /api/chats?page=&limit=`, page by page.
class ChatsBloc extends Bloc<ChatsEvent, ChatsState> {
  ChatsBloc({
    required ChatRepository repository,
    Stream<BlockStatusChange>? blockChanges,
  }) : _repository = repository,
       super(const ChatsState()) {
    on<ChatsLoaded>(_onLoaded);
    on<ChatsRefreshed>(_onRefreshed);
    on<ChatsNextPageRequested>(_onNextPage);
    on<ChatsPartnerBlockChanged>(_onPartnerBlockChanged);
    // A new message (`message:new`) or the socket back online: last
    // message, time and unread count are reloaded (queued refreshes merge).
    _subscriptions = [
      _repository.incomingMessages.listen((_) => _liveRefresh()),
      _repository.reconnected.listen((_) => _liveRefresh()),
      ?blockChanges?.listen(
        (c) => add(ChatsPartnerBlockChanged(c.partnerId, c.isBlocked)),
      ),
    ];
  }

  void _onPartnerBlockChanged(
    ChatsPartnerBlockChanged event,
    Emitter<ChatsState> emit,
  ) {
    if (state.chats.every(
      (c) => c.partnerId != event.partnerId || c.isBlocked == event.isBlocked,
    )) {
      return;
    }
    emit(
      state.copyWith(
        chats: [
          for (final c in state.chats)
            c.partnerId == event.partnerId
                ? c.copyWith(isBlocked: event.isBlocked)
                : c,
        ],
      ),
    );
  }

  late final List<StreamSubscription<Object?>> _subscriptions;

  void _liveRefresh() {
    // Only once the list was loaded (the first load shows its own state).
    if (isClosed || state.status != ChatsStatus.success) return;
    add(const ChatsRefreshed());
  }

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }

  /// Chats per page.
  static const int pageSize = 10;

  final ChatRepository _repository;

  /// A first load or refresh is running: a second one is ignored (no
  /// duplicate calls).
  bool _busy = false;

  /// A next-page request is running.
  bool _loadingMore = false;

  /// Bumped by every full load (which replaces the list), so a next page
  /// that was requested before it is dropped instead of appended to the
  /// new list. A refresh keeps the list, so a next page still applies.
  int _generation = 0;

  /// A refresh was asked for while another request ran: it runs once that
  /// one finishes (several such requests are merged into one call).
  bool _refreshQueued = false;

  /// A queued refresh must restart from page 1 (pull-to-refresh).
  bool _queuedFromFirstPage = false;

  /// The next page was asked for while a load or refresh ran: it loads
  /// once that one finishes (the user may already be at the bottom).
  bool _nextPageQueued = false;

  Future<void> _onLoaded(ChatsLoaded event, Emitter<ChatsState> emit) async {
    if (_busy) return;
    _busy = true;
    try {
      await _load(emit);
      await _runQueuedRefresh(emit);
    } finally {
      _busy = false;
    }
    _runQueuedNextPage();
  }

  Future<void> _runQueuedRefresh(Emitter<ChatsState> emit) async {
    while (_refreshQueued && !emit.isDone) {
      final fromFirstPage = _queuedFromFirstPage;
      _refreshQueued = false;
      _queuedFromFirstPage = false;
      await _refresh(emit, fromFirstPage: fromFirstPage);
    }
  }

  void _runQueuedNextPage() {
    if (!_nextPageQueued || isClosed) return;
    _nextPageQueued = false;
    add(const ChatsNextPageRequested());
  }

  Future<void> _load(Emitter<ChatsState> emit) async {
    _generation++;
    emit(
      state.copyWith(
        status: ChatsStatus.loading,
        clearError: true,
        isLoadingMore: false,
      ),
    );
    try {
      final chats = await _repository.getChats(page: 1, limit: pageSize);
      emit(_firstPage(chats));
    } catch (e) {
      emit(
        state.copyWith(status: ChatsStatus.failure, errorMessage: _message(e)),
      );
    }
  }

  Future<void> _onRefreshed(
    ChatsRefreshed event,
    Emitter<ChatsState> emit,
  ) async {
    // Another load or refresh is running: this one follows it, so the
    // newest activity (e.g. a call just logged) is never missed.
    if (_busy) {
      _refreshQueued = true;
      _queuedFromFirstPage |= event.fromFirstPage;
      return;
    }
    _busy = true;
    try {
      await _refresh(emit, fromFirstPage: event.fromFirstPage);
      await _runQueuedRefresh(emit);
    } finally {
      _busy = false;
    }
    _runQueuedNextPage();
  }

  /// Reloads page 1 while the current list stays on screen.
  Future<void> _refresh(
    Emitter<ChatsState> emit, {
    bool fromFirstPage = false,
  }) async {
    // Nothing on screen yet (first load failed or still running): a full
    // load with the loading state.
    if (state.status != ChatsStatus.success) return _load(emit);
    // Restarting from page 1: a next page still loading for the old list
    // must not be appended to the new one.
    if (fromFirstPage) _generation++;
    emit(state.copyWith(isRefreshing: true, clearError: true));
    try {
      final chats = await _repository.getChats(page: 1, limit: pageSize);
      if (fromFirstPage) {
        emit(_firstPage(chats));
        return;
      }
      emit(_mergeFirstPage(chats));
    } catch (e) {
      // Keep the list; the screen shows the error briefly.
      emit(state.copyWith(isRefreshing: false, errorMessage: _message(e)));
    }
  }

  /// A fresh page 1 on top of the current list. With more pages loaded,
  /// those stay (pagination is kept): chats in page 1 move to the top with
  /// their latest activity, the rest keep their place, none twice.
  ChatsState _mergeFirstPage(List<ChatPreview> firstPage) {
    final seen = <String>{};
    final pageFull = firstPage.length >= pageSize;
    if (state.page <= 1) {
      return state.copyWith(
        status: ChatsStatus.success,
        chats: [
          for (final c in firstPage)
            if (seen.add(c.id)) c,
        ],
        page: 1,
        hasMore: pageFull,
        isRefreshing: false,
      );
    }
    return state.copyWith(
      status: ChatsStatus.success,
      chats: [
        for (final c in firstPage)
          if (seen.add(c.id)) c,
        for (final c in state.chats)
          if (seen.add(c.id)) c,
      ],
      hasMore: state.hasMore || pageFull,
      isRefreshing: false,
    );
  }

  Future<void> _onNextPage(
    ChatsNextPageRequested event,
    Emitter<ChatsState> emit,
  ) async {
    // A load or refresh is running: load the next page right after it.
    if (_busy) {
      _nextPageQueued = true;
      return;
    }
    if (_loadingMore || state.status != ChatsStatus.success || !state.hasMore) {
      return;
    }
    _loadingMore = true;
    final generation = _generation;
    final nextPage = state.page + 1;
    emit(state.copyWith(isLoadingMore: true, clearError: true));
    try {
      final chats = await _repository.getChats(page: nextPage, limit: pageSize);
      if (generation != _generation) return;
      // Skip chats already listed (the list can shift between pages).
      final seen = {for (final c in state.chats) c.id};
      final fresh = [
        for (final c in chats)
          if (seen.add(c.id)) c,
      ];
      emit(
        state.copyWith(
          chats: [...state.chats, ...fresh],
          page: nextPage,
          hasMore: chats.length >= pageSize,
          isLoadingMore: false,
        ),
      );
    } catch (e) {
      if (generation != _generation) return;
      // Keep the list and the page; scrolling again retries.
      emit(state.copyWith(isLoadingMore: false, errorMessage: _message(e)));
    } finally {
      _loadingMore = false;
    }
  }

  /// Page 1 replaces the list and resets pagination.
  static ChatsState _firstPage(List<ChatPreview> chats) {
    final seen = <String>{};
    return ChatsState(
      status: ChatsStatus.success,
      chats: [
        for (final c in chats)
          if (seen.add(c.id)) c,
      ],
      page: 1,
      hasMore: chats.length >= pageSize,
    );
  }

  static String _message(Object error) => error is ApiException
      ? error.message
      : AppStrings.somethingWentWrong;
}
