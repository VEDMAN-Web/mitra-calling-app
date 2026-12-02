import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/models/paginated_list.dart';
import '../../../data/repositories/chat_repository.dart';

part 'chat_details_event.dart';
part 'chat_details_state.dart';

/// One conversation: history over REST, new messages live over the socket.
class ChatDetailsBloc extends Bloc<ChatDetailsEvent, ChatDetailsState> {
  ChatDetailsBloc({required this._repository, required ChatPreview chat})
    : _chat = chat,
      super(ChatDetailsState(hasCallRequest: chat.isCallRequest)) {
    on<ChatDetailsStarted>(_onStarted);
    on<ChatDetailsMoreRequested>(_onMore);
    on<ChatMessageSent>(_onSent);
    on<ChatImageSent>(_onImageSent);
    on<_ChatMessageReceived>(
      (e, emit) =>
          emit(state.copyWith(messages: _merge(state.messages, [e.message]))),
    );
    on<_ChatReconnected>(_onReconnected);
    on<ChatCallRequestDeferred>(
      (e, emit) => emit(state.copyWith(hasCallRequest: false)),
    );
    // Partners never start calls: the user calls once the request is
    // accepted, and that call rings through the incoming-call screen.
    on<ChatCallRequestAccepted>(
      (e, emit) => emit(state.copyWith(hasCallRequest: false)),
    );

    // One subscription each for the life of this screen, cancelled in
    // close(), so reopening the chat never stacks listeners.
    _repository.openConversationId = chat.id;
    _incoming = _repository.incomingMessages
        .where((m) => m.conversationId == chat.id)
        .listen((m) => add(_ChatMessageReceived(m.message)));
    _reconnected = _repository.reconnected.listen(
      (_) => add(const _ChatReconnected()),
    );
    // Held while the chat is open (also reconnects if it had dropped).
    _repository.connect();
  }

  final ChatRepository _repository;
  final ChatPreview _chat;
  late final StreamSubscription<IncomingChatMessage> _incoming;
  late final StreamSubscription<void> _reconnected;

  /// Loads the first page (also marks the chat read). Used for retry too.
  Future<void> _onStarted(
    ChatDetailsStarted event,
    Emitter<ChatDetailsState> emit,
  ) async {
    emit(state.copyWith(isLoading: true, error: null));
    try {
      final page = await _repository.fetchMessages(_chat.id);
      // Keep anything that arrived live while the page was loading.
      final live = state.messages.items;
      final loaded = state.messages.withPage(page, reset: true);
      emit(state.copyWith(messages: _merge(loaded, live), isLoading: false));
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: ApiException.messageOf(e)));
    }
  }

  Future<void> _onMore(
    ChatDetailsMoreRequested event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (state.isLoading || !state.messages.canLoadMore) return;
    emit(state.copyWith(messages: state.messages.loadingMore(true)));
    try {
      final page = await _repository.fetchMessages(
        _chat.id,
        page: state.messages.nextPage,
      );
      emit(
        state.copyWith(
          messages: _merge(state.messages.withPage(page), const []),
        ),
      );
    } catch (_) {
      emit(state.copyWith(messages: state.messages.loadingMore(false)));
    }
  }

  /// Sends over the socket. The message joins the thread from the ack or
  /// from `message:new`, whichever lands first; the other is dropped as a
  /// duplicate. On failure the draft stays in the composer.
  Future<void> _onSent(
    ChatMessageSent event,
    Emitter<ChatDetailsState> emit,
  ) async {
    final text = event.text.trim();
    if (text.isEmpty || state.isSending) return;
    emit(state.copyWith(isSending: true));
    try {
      final saved = await _repository.sendMessage(_chat.id, text);
      emit(
        state.copyWith(
          isSending: false,
          messages: _merge(state.messages, [saved]),
          sentCount: state.sentCount + 1,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          isSending: false,
          notice: ApiException.messageOf(e),
          noticeId: state.noticeId + 1,
        ),
      );
    }
  }

  /// Uploads a photo over REST. It joins the thread from the response (or
  /// from `message:new`, whichever lands first). Shares the sending guard
  /// with text, so two sends never overlap.
  Future<void> _onImageSent(
    ChatImageSent event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (state.isSending) return;
    emit(state.copyWith(isSending: true, isSendingImage: true));
    try {
      final saved = await _repository.sendImage(_chat.id, event.path);
      emit(
        state.copyWith(
          isSending: false,
          isSendingImage: false,
          messages: _merge(state.messages, [saved]),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          isSending: false,
          isSendingImage: false,
          notice: ApiException.messageOf(e),
          noticeId: state.noticeId + 1,
        ),
      );
    }
  }

  /// Back online: fetch the latest page and add anything missed.
  Future<void> _onReconnected(
    _ChatReconnected event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (state.messages.page == 0) {
      // The first load failed or is still running.
      if (!state.isLoading) add(const ChatDetailsStarted());
      return;
    }
    try {
      final page = await _repository.fetchMessages(_chat.id);
      emit(state.copyWith(messages: _merge(state.messages, page.items)));
    } catch (_) {
      // Keep what's on screen; the next reconnect tries again.
    }
  }

  /// Adds [incoming] to [current] once per message id, oldest first.
  static PagedItems<ChatMessage> _merge(
    PagedItems<ChatMessage> current,
    List<ChatMessage> incoming,
  ) {
    final seen = <String>{};
    final merged = <ChatMessage>[];
    for (final m in [...current.items, ...incoming]) {
      if (m.id.isNotEmpty && !seen.add(m.id)) continue;
      merged.add(m);
    }
    if (merged.every((m) => m.createdAt != null)) {
      // Stable sort by time: ties keep their order.
      final indexed = merged.indexed.toList()
        ..sort((a, b) {
          final byTime = a.$2.createdAt!.compareTo(b.$2.createdAt!);
          return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
        });
      return current.withItems([for (final (_, m) in indexed) m]);
    }
    return current.withItems(merged);
  }

  @override
  Future<void> close() async {
    if (_repository.openConversationId == _chat.id) {
      _repository.openConversationId = null;
    }
    _repository.disconnect();
    await _incoming.cancel();
    await _reconnected.cancel();
    return super.close();
  }
}
