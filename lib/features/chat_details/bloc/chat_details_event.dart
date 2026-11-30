part of 'chat_details_bloc.dart';

sealed class ChatDetailsEvent extends Equatable {
  const ChatDetailsEvent();

  @override
  List<Object?> get props => [];
}

/// Screen opened (and Retry after an error): loads page 1 (newest).
class ChatDetailsLoaded extends ChatDetailsEvent {
  const ChatDetailsLoaded();
}

/// Scrolled up to the oldest loaded message: loads the next older page.
class ChatDetailsOlderRequested extends ChatDetailsEvent {
  const ChatDetailsOlderRequested();
}
