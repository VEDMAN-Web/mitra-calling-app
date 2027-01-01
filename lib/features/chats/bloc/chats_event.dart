part of 'chats_bloc.dart';

sealed class ChatsEvent extends Equatable {
  const ChatsEvent();

  @override
  List<Object?> get props => [];
}

/// First load (and Retry after an error): shows the loading state.
class ChatsLoaded extends ChatsEvent {
  const ChatsLoaded();
}

/// Pull-to-refresh or the Chats tab opened again: reloads while the
/// current list stays on screen.
///
/// [fromFirstPage] (pull-to-refresh): the list restarts from page 1 and
/// later pages load again on scroll. Otherwise (a call logged, the tab or a
/// chat closed) page 1 is merged into the list and loaded pages stay.
class ChatsRefreshed extends ChatsEvent {
  const ChatsRefreshed({this.fromFirstPage = false});

  final bool fromFirstPage;

  @override
  List<Object?> get props => [fromFirstPage];
}

/// The list was scrolled near its end: loads the next page, if any.
class ChatsNextPageRequested extends ChatsEvent {
  const ChatsNextPageRequested();
}

/// Live block / unblock update for one partner.
class ChatsPartnerBlockChanged extends ChatsEvent {
  const ChatsPartnerBlockChanged(this.partnerId, this.isBlocked);

  final String partnerId;
  final bool isBlocked;

  @override
  List<Object?> get props => [partnerId, isBlocked];
}
