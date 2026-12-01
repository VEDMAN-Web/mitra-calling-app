part of 'chat_details_bloc.dart';

class ChatDetailsState extends Equatable {
  const ChatDetailsState({
    this.messages = const PagedItems(),
    this.isLoading = true,
    this.error,
    this.hasCallRequest = false,
    this.acceptedCalls = 0,
    this.isSending = false,
    this.sentCount = 0,
    this.notice,
    this.noticeId = 0,
  });

  /// Oldest to newest.
  final PagedItems<ChatMessage> messages;
  final bool isLoading;
  final String? error;

  /// The pending video call request card is showing.
  final bool hasCallRequest;

  /// Bumped each time a request is accepted, so the view opens the call once.
  final int acceptedCalls;

  /// A message is waiting for the server's ack.
  final bool isSending;

  /// Bumped on each sent message, so the composer clears its draft once.
  final int sentCount;

  /// One-off message for the partner, keyed by [noticeId].
  final String? notice;
  final int noticeId;

  static const Object _keep = Object();

  ChatDetailsState copyWith({
    PagedItems<ChatMessage>? messages,
    bool? isLoading,
    Object? error = _keep,
    bool? hasCallRequest,
    int? acceptedCalls,
    bool? isSending,
    int? sentCount,
    String? notice,
    int? noticeId,
  }) => ChatDetailsState(
    messages: messages ?? this.messages,
    isLoading: isLoading ?? this.isLoading,
    error: identical(error, _keep) ? this.error : error as String?,
    hasCallRequest: hasCallRequest ?? this.hasCallRequest,
    acceptedCalls: acceptedCalls ?? this.acceptedCalls,
    isSending: isSending ?? this.isSending,
    sentCount: sentCount ?? this.sentCount,
    notice: notice ?? this.notice,
    noticeId: noticeId ?? this.noticeId,
  );

  @override
  List<Object?> get props => [
    messages,
    isLoading,
    error,
    hasCallRequest,
    acceptedCalls,
    isSending,
    sentCount,
    notice,
    noticeId,
  ];
}
