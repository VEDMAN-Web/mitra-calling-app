part of 'chats_bloc.dart';

sealed class ChatsEvent extends Equatable {
  const ChatsEvent();

  @override
  List<Object?> get props => [];
}

class ChatsStarted extends ChatsEvent {
  const ChatsStarted();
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
