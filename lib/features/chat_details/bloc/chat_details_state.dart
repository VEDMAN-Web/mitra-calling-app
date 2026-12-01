part of 'chat_details_bloc.dart';

class ChatDetailsState extends Equatable {
  const ChatDetailsState({
    this.messages = const [],
    this.isLoading = true,
    this.hasCallRequest = false,
    this.acceptedCalls = 0,
  });

  final List<ChatMessage> messages;
  final bool isLoading;

  /// The pending video call request card is showing.
  final bool hasCallRequest;

  /// Bumped each time a request is accepted, so the view opens the call once.
  final int acceptedCalls;

  ChatDetailsState copyWith({
    List<ChatMessage>? messages,
    bool? isLoading,
    bool? hasCallRequest,
    int? acceptedCalls,
  }) => ChatDetailsState(
    messages: messages ?? this.messages,
    isLoading: isLoading ?? this.isLoading,
    hasCallRequest: hasCallRequest ?? this.hasCallRequest,
    acceptedCalls: acceptedCalls ?? this.acceptedCalls,
  );

  @override
  List<Object?> get props => [
    messages,
    isLoading,
    hasCallRequest,
    acceptedCalls,
  ];
}
