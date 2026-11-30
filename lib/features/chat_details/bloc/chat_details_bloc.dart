import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/repositories/chat_repository.dart';

part 'chat_details_event.dart';
part 'chat_details_state.dart';

/// Loads one chat's messages from `GET /api/chats/{id}/messages`, page by
/// page: page 1 holds the newest [pageSize] messages, higher pages older
/// ones.
class ChatDetailsBloc extends Bloc<ChatDetailsEvent, ChatDetailsState> {
  ChatDetailsBloc({
    required ChatRepository repository,
    required this.conversationId,
  }) : _repository = repository,
       super(const ChatDetailsState()) {
    on<ChatDetailsLoaded>(_onLoaded);
    on<ChatDetailsOlderRequested>(_onOlderRequested);
  }

  static const int pageSize = 30;

  final ChatRepository _repository;
  final String conversationId;

  /// A request is running: another one is ignored (no duplicate calls).
  bool _busy = false;

  Future<void> _onLoaded(
    ChatDetailsLoaded event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (_busy) return;
    // No conversation with this partner yet (opened from Profile Details):
    // an empty chat, nothing to load.
    if (conversationId.isEmpty) {
      emit(
        const ChatDetailsState(
          status: ChatDetailsStatus.success,
          page: 1,
          hasMore: false,
        ),
      );
      return;
    }
    _busy = true;
    emit(state.copyWith(status: ChatDetailsStatus.loading, clearError: true));
    try {
      final response = await _repository.getMessages(
        conversationId,
        page: 1,
        limit: pageSize,
      );
      emit(
        ChatDetailsState(
          status: ChatDetailsStatus.success,
          messages: merge(const [], response.messages),
          page: 1,
          hasMore: response.hasMore,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: ChatDetailsStatus.failure,
          errorMessage: _message(e),
        ),
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> _onOlderRequested(
    ChatDetailsOlderRequested event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (_busy || state.status != ChatDetailsStatus.success || !state.hasMore) {
      return;
    }
    _busy = true;
    emit(state.copyWith(isLoadingMore: true, loadMoreFailed: false));
    try {
      final next = state.page + 1;
      final response = await _repository.getMessages(
        conversationId,
        page: next,
        limit: pageSize,
      );
      final merged = merge(state.messages, response.messages);
      emit(
        state.copyWith(
          messages: merged,
          page: next,
          // Nothing new came back: stop asking.
          hasMore: response.hasMore && merged.length > state.messages.length,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      emit(state.copyWith(isLoadingMore: false, loadMoreFailed: true));
    } finally {
      _busy = false;
    }
  }

  /// [current] plus [incoming] without duplicates (same id), oldest first.
  static List<ChatMessage> merge(
    List<ChatMessage> current,
    List<ChatMessage> incoming,
  ) {
    final seen = <String>{};
    final all = <ChatMessage>[];
    for (final m in [...current, ...incoming]) {
      if (m.id.isNotEmpty && !seen.add(m.id)) continue;
      all.add(m);
    }
    // Stable sort by time; messages without a time keep their place.
    final indexed = all.indexed.toList()
      ..sort((a, b) {
        final ta = a.$2.createdAt;
        final tb = b.$2.createdAt;
        if (ta != null && tb != null) {
          final c = ta.compareTo(tb);
          if (c != 0) return c;
        }
        return a.$1.compareTo(b.$1);
      });
    return [for (final (_, m) in indexed) m];
  }

  static String _message(Object error) => error is ApiException
      ? error.message
      : 'Something went wrong. Please try again.';
}
