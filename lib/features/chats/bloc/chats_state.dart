part of 'chats_bloc.dart';

enum ChatsStatus { initial, loading, success, failure }

class ChatsState extends Equatable {
  const ChatsState({
    this.status = ChatsStatus.initial,
    this.chats = const [],
    this.errorMessage,
    this.isRefreshing = false,
    this.page = 0,
    this.hasMore = true,
    this.isLoadingMore = false,
  });

  final ChatsStatus status;
  final List<ChatPreview> chats;
  final String? errorMessage;

  /// A refresh is running while the current list stays on screen.
  final bool isRefreshing;

  /// The last page loaded (0 = none yet).
  final int page;

  /// The last page was full, so another page may exist.
  final bool hasMore;

  /// The next page is loading below the current list.
  final bool isLoadingMore;

  bool get isLoading =>
      status == ChatsStatus.initial || status == ChatsStatus.loading;

  ChatsState copyWith({
    ChatsStatus? status,
    List<ChatPreview>? chats,
    String? errorMessage,
    bool clearError = false,
    bool? isRefreshing,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
  }) => ChatsState(
    status: status ?? this.status,
    chats: chats ?? this.chats,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
  );

  @override
  List<Object?> get props => [
    status,
    chats,
    errorMessage,
    isRefreshing,
    page,
    hasMore,
    isLoadingMore,
  ];
}
