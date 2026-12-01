part of 'chat_details_bloc.dart';

sealed class ChatDetailsEvent extends Equatable {
  const ChatDetailsEvent();

  @override
  List<Object?> get props => [];
}

class ChatDetailsStarted extends ChatDetailsEvent {
  const ChatDetailsStarted();
}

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
