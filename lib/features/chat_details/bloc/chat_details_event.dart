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

/// `message:new` from the socket (any conversation; others are ignored).
class ChatDetailsMessageReceived extends ChatDetailsEvent {
  const ChatDetailsMessageReceived(this.message);

  final IncomingChatMessage message;

  @override
  List<Object?> get props => [message.conversationId, message.message];
}

/// The socket reconnected: the newest messages are loaded again.
class ChatDetailsResynced extends ChatDetailsEvent {
  const ChatDetailsResynced();
}

/// Sends [text] to this conversation (`message:send`).
class ChatDetailsMessageSent extends ChatDetailsEvent {
  const ChatDetailsMessageSent(this.text);

  final String text;

  @override
  List<Object?> get props => [text];
}

/// Sends the image at [imagePath] to this conversation
/// (`POST .../messages/image`).
class ChatDetailsImageSent extends ChatDetailsEvent {
  const ChatDetailsImageSent(this.imagePath);

  final String imagePath;

  @override
  List<Object?> get props => [imagePath];
}

/// Live block / unblock update for this conversation's partner.
class ChatDetailsBlockStatusChanged extends ChatDetailsEvent {
  const ChatDetailsBlockStatusChanged(this.isBlocked);

  final bool isBlocked;

  @override
  List<Object?> get props => [isBlocked];
}
