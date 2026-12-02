import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/chat_log.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../data/repositories/discover_repository.dart';

/// Whether the chat partner is online, for the chat header: `isOnline` from
/// `GET /api/discover/{partnerId}` when the screen opens, then live
/// `partner:status_changed` events, and read again after a socket
/// reconnect (nothing is replayed). Unknown (null) until the first answer,
/// or when it failed: the header then shows no status instead of a guess.
class ChatPartnerStatusBloc
    extends Bloc<ChatPartnerStatusEvent, ChatPartnerStatusState> {
  ChatPartnerStatusBloc({
    required DiscoverRepository repository,
    required this.partnerId,
    Stream<PartnerStatusChange>? statusChanges,
    Stream<void>? reconnected,
  }) : _repository = repository,
       super(const ChatPartnerStatusState()) {
    on<ChatPartnerStatusRequested>((_, emit) => _load(emit));
    on<_ChatPartnerStatusChanged>(
      (e, emit) => emit(ChatPartnerStatusState(isOnline: e.isOnline)),
    );
    _subscriptions = [
      ?statusChanges?.listen((c) {
        if (c.partnerId == partnerId) {
          add(_ChatPartnerStatusChanged(c.isOnline));
        }
      }),
      ?reconnected?.listen((_) => add(const ChatPartnerStatusRequested())),
    ];
  }

  final DiscoverRepository _repository;
  final String partnerId;
  late final List<StreamSubscription<Object?>> _subscriptions;
  bool _loading = false;

  Future<void> _load(Emitter<ChatPartnerStatusState> emit) async {
    // A chat opened without a partner id (should not happen): no status.
    if (partnerId.isEmpty || _loading) return;
    _loading = true;
    try {
      final response = await _repository.getPartnerDetails(partnerId);
      emit(ChatPartnerStatusState(isOnline: response.profile.isOnline));
    } catch (e, stack) {
      // Keep what is shown (unknown, or the last known status).
      ChatLog.failure('partner status of $partnerId failed', e, stack);
    } finally {
      _loading = false;
    }
  }

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }
}

sealed class ChatPartnerStatusEvent extends Equatable {
  const ChatPartnerStatusEvent();

  @override
  List<Object?> get props => [];
}

/// Read the partner's status from the API (screen opened / reconnected).
class ChatPartnerStatusRequested extends ChatPartnerStatusEvent {
  const ChatPartnerStatusRequested();
}

class _ChatPartnerStatusChanged extends ChatPartnerStatusEvent {
  const _ChatPartnerStatusChanged(this.isOnline);

  final bool isOnline;

  @override
  List<Object?> get props => [isOnline];
}

class ChatPartnerStatusState extends Equatable {
  const ChatPartnerStatusState({this.isOnline});

  /// Null while unknown.
  final bool? isOnline;

  @override
  List<Object?> get props => [isOnline];
}
