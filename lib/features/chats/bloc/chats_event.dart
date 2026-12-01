part of 'chats_bloc.dart';

sealed class ChatsEvent extends Equatable {
  const ChatsEvent();

  @override
  List<Object?> get props => [];
}

class ChatsStarted extends ChatsEvent {
  const ChatsStarted();
}

/// The list neared its end: load the next page of the active filter.
class ChatsMoreRequested extends ChatsEvent {
  const ChatsMoreRequested();
}

class ChatsFilterSelected extends ChatsEvent {
  const ChatsFilterSelected(this.filter);
  final ChatFilter filter;

  @override
  List<Object?> get props => [filter];
}

class ChatsSearchToggled extends ChatsEvent {
  const ChatsSearchToggled();
}

class ChatsQueryChanged extends ChatsEvent {
  const ChatsQueryChanged(this.query);
  final String query;

  @override
  List<Object?> get props => [query];
}

/// A `message:new` for one of the partner's conversations.
class _ChatsMessageReceived extends ChatsEvent {
  const _ChatsMessageReceived(this.incoming);
  final IncomingChatMessage incoming;

  @override
  List<Object?> get props => [incoming];
}
