part of 'chat_details_bloc.dart';

sealed class ChatDetailsEvent extends Equatable {
  const ChatDetailsEvent();

  @override
  List<Object?> get props => [];
}

class ChatDetailsStarted extends ChatDetailsEvent {
  const ChatDetailsStarted();
}

/// Scrolled to the end: load the next page of messages.
class ChatDetailsMoreRequested extends ChatDetailsEvent {
  const ChatDetailsMoreRequested();
}

/// Send tapped in the composer.
class ChatMessageSent extends ChatDetailsEvent {
  const ChatMessageSent(this.text);
  final String text;

  @override
  List<Object?> get props => [text];
}

/// "Later" on the video call request card.
class ChatCallRequestDeferred extends ChatDetailsEvent {
  const ChatCallRequestDeferred();
}

/// "Accept" on the video call request card.
class ChatCallRequestAccepted extends ChatDetailsEvent {
  const ChatCallRequestAccepted();
}

/// A `message:new` for this conversation.
class _ChatMessageReceived extends ChatDetailsEvent {
  const _ChatMessageReceived(this.message);
  final ChatMessage message;

  @override
  List<Object?> get props => [message];
}

/// The socket came back after a drop.
class _ChatReconnected extends ChatDetailsEvent {
  const _ChatReconnected();
}

/// A photo was picked with the composer's + button.
class ChatImageSent extends ChatDetailsEvent {
  const ChatImageSent(this.path);
  final String path;

  @override
  List<Object?> get props => [path];
}
