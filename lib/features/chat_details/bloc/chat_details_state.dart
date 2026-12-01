part of 'chat_details_bloc.dart';

enum ChatDetailsStatus { initial, loading, success, failure }

class ChatDetailsState extends Equatable {
  const ChatDetailsState({
    this.status = ChatDetailsStatus.initial,
    this.messages = const [],
    this.page = 0,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.errorMessage,
    this.isSending = false,
    this.sendError,
  });

  final ChatDetailsStatus status;

  /// Oldest first (chronological order).
  final List<ChatMessage> messages;

  /// Last page loaded (page 1 = newest messages).
  final int page;

  /// Older messages may exist on the server.
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final String? errorMessage;

  /// A `message:send` is waiting for its ack.
  final bool isSending;

  /// Why the last send failed (null after a successful one).
  final String? sendError;

  bool get isLoading =>
      status == ChatDetailsStatus.initial ||
      status == ChatDetailsStatus.loading;

  ChatDetailsState copyWith({
    ChatDetailsStatus? status,
    List<ChatMessage>? messages,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    String? errorMessage,
    bool clearError = false,
    bool? isSending,
    String? sendError,
    bool clearSendError = false,
  }) => ChatDetailsState(
    status: status ?? this.status,
    messages: messages ?? this.messages,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    isSending: isSending ?? this.isSending,
    sendError: clearSendError ? null : sendError ?? this.sendError,
  );

  @override
  List<Object?> get props => [
    status,
    messages,
    page,
    hasMore,
    isLoadingMore,
    loadMoreFailed,
    errorMessage,
    isSending,
    sendError,
  ];
}
