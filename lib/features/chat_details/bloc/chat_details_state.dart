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
    this.isSendingImage = false,
    this.sendError,
    this.isBlocked = false,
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

  /// An image upload is running.
  final bool isSendingImage;

  /// Why the last send failed (null after a successful one).
  final String? sendError;

  /// Whether **this user** has blocked this conversation's partner.
  final bool isBlocked;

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
    bool? isSendingImage,
    String? sendError,
    bool clearSendError = false,
    bool? isBlocked,
  }) => ChatDetailsState(
    status: status ?? this.status,
    messages: messages ?? this.messages,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    isSending: isSending ?? this.isSending,
    isSendingImage: isSendingImage ?? this.isSendingImage,
    sendError: clearSendError ? null : sendError ?? this.sendError,
    isBlocked: isBlocked ?? this.isBlocked,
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
    isSendingImage,
    sendError,
    isBlocked,
  ];
}
