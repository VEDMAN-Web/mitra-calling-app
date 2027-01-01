import 'dart:async';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/safety_repository.dart';

part 'chat_details_event.dart';
part 'chat_details_state.dart';

/// Loads one chat's messages from `GET /api/chats/{id}/messages`, page by
/// page: page 1 holds the newest [pageSize] messages, higher pages older
/// ones. New messages of this conversation arrive live (`message:new`),
/// and [ChatDetailsMessageSent] sends one (`message:send`).
class ChatDetailsBloc extends Bloc<ChatDetailsEvent, ChatDetailsState> {
  ChatDetailsBloc({
    required ChatRepository repository,
    DiscoverRepository? discoverRepository,
    SafetyRepository? safetyRepository,
    required String conversationId,
    this.partnerId = '',
    bool initialIsBlocked = false,
  }) : _repository = repository,
       _discoverRepository = discoverRepository,
       _safetyRepository = safetyRepository,
       _conversationId = conversationId,
       super(ChatDetailsState(isBlocked: initialIsBlocked)) {
    on<ChatDetailsLoaded>(_onLoaded);
    on<ChatDetailsOlderRequested>(_onOlderRequested);
    on<ChatDetailsMessageReceived>(_onMessageReceived);
    on<ChatDetailsResynced>(_onResynced);
    on<ChatDetailsMessageSent>(_onMessageSent);
    on<ChatDetailsImageSent>(_onImageSent);
    on<ChatDetailsBlockStatusChanged>(
      (event, emit) => emit(state.copyWith(isBlocked: event.isBlocked)),
    );
    _subscriptions = [
      _repository.incomingMessages.listen(
        (m) => add(ChatDetailsMessageReceived(m)),
      ),
      _repository.reconnected.listen((_) => add(const ChatDetailsResynced())),
      ?safetyRepository?.blockChanges.listen((change) {
        if (partnerId.isNotEmpty && change.partnerId == partnerId) {
          add(ChatDetailsBlockStatusChanged(change.isBlocked));
        }
      }),
    ];
    ChatLog.log(
      ChatLog.open,
      'chat opened: conversationId=${conversationId.isEmpty ? '(none yet)' : conversationId} '
      'partnerId=${partnerId.isEmpty ? '-' : partnerId} '
      'socketConnected=${_repository.isLiveConnected}',
    );
  }

  static const int pageSize = 30;

  final ChatRepository _repository;
  final DiscoverRepository? _discoverRepository;
  final SafetyRepository? _safetyRepository;
  static final Random _random = Random();
  static final Map<String, Timer> _fakeReplyTimers = {};
  static final Map<String, bool> _isRealPartnerCache = {};

  /// The other person (finds the conversation when it did not exist yet).
  final String partnerId;

  String _conversationId;

  /// Empty when there is no conversation with the partner yet (opened from
  /// Profile Details); set once one appears.
  String get conversationId => _conversationId;

  late final List<StreamSubscription<Object?>> _subscriptions;

  /// A request is running: another one is ignored (no duplicate calls).
  bool _busy = false;

  Future<void> _onLoaded(
    ChatDetailsLoaded event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (_busy) return;
    // No conversation with this partner yet (opened from Profile Details):
    // an empty chat, nothing to load.
    if (_conversationId.isEmpty) {
      emit(
        ChatDetailsState(
          status: ChatDetailsStatus.success,
          page: 1,
          hasMore: false,
          isBlocked: state.isBlocked,
        ),
      );
      return;
    }
    _busy = true;
    emit(state.copyWith(status: ChatDetailsStatus.loading, clearError: true));
    try {
      final response = await _repository.getMessages(
        _conversationId,
        page: 1,
        limit: pageSize,
      );
      final targetPartner = response.partnerId.isNotEmpty
          ? response.partnerId
          : partnerId;
      if (targetPartner.isNotEmpty) {
        _safetyRepository?.notePartnerBlocked(
          targetPartner,
          response.isBlocked,
        );
      }
      emit(
        state.copyWith(
          status: ChatDetailsStatus.success,
          // Live messages that arrived while loading are kept.
          messages: merge(state.messages, response.messages),
          page: 1,
          hasMore: response.hasMore,
          isLoadingMore: false,
          loadMoreFailed: false,
          isBlocked: response.isBlocked,
        ),
      );
    } catch (e, stack) {
      ChatLog.failure('loading messages of $_conversationId failed', e, stack);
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
        _conversationId,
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
    } catch (e, stack) {
      ChatLog.failure('loading older messages failed', e, stack);
      emit(state.copyWith(isLoadingMore: false, loadMoreFailed: true));
    } finally {
      _busy = false;
    }
  }

  /// `message:new`: kept when it belongs to this conversation (each
  /// message once, in time order).
  Future<void> _onMessageReceived(
    ChatDetailsMessageReceived event,
    Emitter<ChatDetailsState> emit,
  ) async {
    final incoming = event.message;
    // No conversation was known: the first message with this partner may
    // have just created it.
    if (_conversationId.isEmpty && !await _adopt(incoming.conversationId)) {
      return;
    }
    if (incoming.conversationId != _conversationId) return;
    emit(state.copyWith(messages: merge(state.messages, [incoming.message])));
    // Mark as read on the backend right away since the user is already
    // viewing this partner's chat details screen.
    if (!incoming.message.fromMe && _conversationId.isNotEmpty) {
      unawaited(
        _repository.getMessages(_conversationId, page: 1, limit: 1).then(
          (_) {},
          onError: (Object _) {},
        ),
      );
    }
  }

  /// Whether [conversationId] is the conversation with [partnerId] (it
  /// then becomes this chat's).
  Future<bool> _adopt(String conversationId) async {
    if (partnerId.isEmpty) return false;
    try {
      final chat = await _repository.findChatWithPartner(partnerId);
      if (chat == null || chat.id != conversationId) return false;
      if (_conversationId.isEmpty) {
        _conversationId = chat.id;
        ChatLog.log(ChatLog.open, 'conversation appeared: $conversationId');
      }
      return _conversationId == conversationId;
    } catch (e, stack) {
      ChatLog.failure(
        'finding the conversation with $partnerId failed',
        e,
        stack,
      );
      return false;
    }
  }

  /// Back online after a connection loss: the newest page is merged in, so
  /// messages sent meanwhile appear (older pages already loaded stay).
  Future<void> _onResynced(
    ChatDetailsResynced event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (_conversationId.isEmpty || _busy) return;
    if (state.status == ChatDetailsStatus.failure) {
      // The first load failed (e.g. offline): load again.
      add(const ChatDetailsLoaded());
      return;
    }
    if (state.status != ChatDetailsStatus.success) return;
    try {
      final response = await _repository.getMessages(
        _conversationId,
        page: 1,
        limit: pageSize,
      );
      emit(
        state.copyWith(
          messages: merge(state.messages, response.messages),
          isBlocked: response.isBlocked,
        ),
      );
    } catch (e, stack) {
      // The list stays; the next reconnect or reopen tries again.
      ChatLog.failure('reload after reconnect failed', e, stack);
    }
  }

  /// `message:send` with this conversation's id. While it waits for the
  /// ack [ChatDetailsState.isSending] is true; the saved message is added
  /// (and not again when its `message:new` arrives).
  Future<void> _onMessageSent(
    ChatDetailsMessageSent event,
    Emitter<ChatDetailsState> emit,
  ) async {
    final text = event.text.trim();
    if (text.isEmpty || state.isSending) return;
    emit(state.copyWith(isSending: true, clearSendError: true));
    try {
      if (_conversationId.isEmpty && partnerId.isNotEmpty) {
        // It may have been created since the screen opened.
        final chat = await _repository.findChatWithPartner(partnerId);
        if (chat != null && _conversationId.isEmpty) {
          _conversationId = chat.id;
          ChatLog.log(ChatLog.open, 'found conversationId=${chat.id}');
        }
      }
      final ChatMessage saved;
      if (_conversationId.isNotEmpty && _repository.isLiveConnected) {
        // Documented real-time path: message:send {conversationId, text}.
        saved = await _repository.sendMessage(
          conversationId: _conversationId,
          text: text,
        );
      } else if (partnerId.isNotEmpty) {
        // No conversation yet (message:send needs its id and the socket
        // cannot create one), or the socket is down: the documented
        // POST /api/chats/message creates the conversation if needed.
        ChatLog.log(
          ChatLog.send,
          'POST /api/chats/message {partnerId: $partnerId, chatRole: user} '
          '(${_conversationId.isEmpty ? 'no conversation yet' : 'socket not connected'})',
        );
        final result = await _repository.sendUserMessage(
          partnerId: partnerId,
          message: text,
        );
        if (_conversationId.isEmpty) {
          _conversationId = result.conversationId;
          ChatLog.log(
            ChatLog.open,
            'conversation created: conversationId=$_conversationId',
          );
        }
        ChatLog.log(ChatLog.send, 'saved _id=${result.message.id}');
        saved = result.message;
      } else {
        // Opened from the chat list (it always has the conversation id),
        // with the socket down: message:send cannot be emitted.
        saved = await _repository.sendMessage(
          conversationId: _conversationId,
          text: text,
        );
      }
      emit(
        state.copyWith(
          isSending: false,
          messages: merge(state.messages, [saved]),
        ),
      );
      _scheduleFakePartnerReply();
    } catch (e, stack) {
      ChatLog.failure(
        'send failed (conversationId=${_conversationId.isEmpty ? '-' : _conversationId}, '
        'partnerId=${partnerId.isEmpty ? '-' : partnerId})',
        e,
        stack,
      );
      emit(state.copyWith(isSending: false, sendError: _message(e)));
    }
  }

  /// `POST /api/chats/{id}/messages/image`: sends a photo. Unlike text,
  /// the image API has no "create by partnerId" variant, so it only works
  /// once a conversation exists (the first message with a new partner must
  /// be text).
  Future<void> _onImageSent(
    ChatDetailsImageSent event,
    Emitter<ChatDetailsState> emit,
  ) async {
    if (state.isSending || state.isSendingImage) return;
    if (_conversationId.isEmpty) {
      ChatLog.log(ChatLog.send, 'image not sent: no conversation yet');
      emit(state.copyWith(sendError: AppStrings.chatImageNeedsConversation));
      return;
    }
    emit(state.copyWith(isSendingImage: true, clearSendError: true));
    try {
      ChatLog.log(
        ChatLog.send,
        'POST /api/chats/$_conversationId/messages/image',
      );
      final saved = await _repository.sendImageMessage(
        conversationId: _conversationId,
        imagePath: event.imagePath,
      );
      ChatLog.log(ChatLog.send, 'image saved _id=${saved.id}');
      emit(
        state.copyWith(
          isSendingImage: false,
          messages: merge(state.messages, [saved]),
        ),
      );
      _scheduleFakePartnerReply();
    } catch (e, stack) {
      ChatLog.failure(
        'image send failed (conversationId=$_conversationId)',
        e,
        stack,
      );
      final String errorMessage;
      if (e is ApiException && e.statusCode == 422) {
        errorMessage = e.message.trim().isNotEmpty
            ? e.message
            : AppStrings.imageNotAllowed;
      } else if (e is ApiException && e.statusCode == 429) {
        errorMessage = e.message.trim().isNotEmpty
            ? e.message
            : AppStrings.serverBusyRetryLater;
      } else {
        errorMessage = _message(e);
      }
      emit(state.copyWith(isSendingImage: false, sendError: errorMessage));
    }
  }

  void _scheduleFakePartnerReply() {
    final pid = partnerId;
    final discover = _discoverRepository;
    if (pid.isEmpty || discover == null) return;
    final repository = _repository;
    final convId = _conversationId;
    _fakeReplyTimers[pid]?.cancel();
    _fakeReplyTimers[pid] = Timer(const Duration(seconds: 5), () {
      _fakeReplyTimers.remove(pid);
      unawaited(
        _deliverFakePartnerReply(
          repository: repository,
          discover: discover,
          partnerId: pid,
          onSaved: (savedConvId, savedMsg) {
            if (isClosed) return;
            if (savedMsg != null) {
              add(
                ChatDetailsMessageReceived(
                  IncomingChatMessage(
                    conversationId: savedConvId.isNotEmpty
                        ? savedConvId
                        : convId,
                    message: savedMsg,
                  ),
                ),
              );
            } else {
              add(const ChatDetailsResynced());
            }
          },
        ),
      );
    });
  }

  static Future<void> _deliverFakePartnerReply({
    required ChatRepository repository,
    required DiscoverRepository discover,
    required String partnerId,
    required void Function(String conversationId, ChatMessage? message) onSaved,
  }) async {
    var isReal = _isRealPartnerCache[partnerId];
    if (isReal == null) {
      try {
        final details = await discover.getPartnerDetails(partnerId);
        isReal = details.profile.isReal;
        _isRealPartnerCache[partnerId] = isReal;
      } catch (_) {
        return;
      }
    }
    if (isReal) return;
    try {
      var choices = await repository.getQuickMessages();
      if (choices.isEmpty) {
        choices = AppStrings.simulatedPartnerMessages;
      }
      if (choices.isEmpty) return;
      final text = choices[_random.nextInt(choices.length)];
      final saved = await repository.sendPartnerMessageWithResult(
        partnerId: partnerId,
        message: text,
      );
      onSaved(saved.conversationId, saved.message);
    } catch (e, stack) {
      ChatLog.failure('fake partner reply failed', e, stack);
    }
  }

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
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
      : AppStrings.somethingWentWrong;
}
