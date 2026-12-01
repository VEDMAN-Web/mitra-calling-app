part of 'chats_bloc.dart';

enum ChatFilter { all, unread, calls }

class ChatsState extends Equatable {
  const ChatsState({
    this.chats = const PagedItems(),
    this.calls = const PagedItems(),
    this.isRefreshing = false,
    this.error,
    this.callsError,
    this.filter = ChatFilter.all,
    this.isSearching = false,
    this.query = '',
  });

  final PagedItems<ChatPreview> chats;
  final PagedItems<CallRecord> calls;
  final bool isRefreshing;

  /// Loading conversations failed.
  final String? error;

  /// Loading call history failed.
  final String? callsError;
  final ChatFilter filter;
  final bool isSearching;
  final String query;

  /// First load still running.
  bool get isLoading => chats.page == 0 && error == null;

  /// Totals shown on the filter chips. Unread is counted across the
  /// conversations loaded so far (the API has no unread total).
  Map<ChatFilter, int> get counts => {
    ChatFilter.all: chats.total ?? chats.items.length,
    ChatFilter.unread: chats.items.where((c) => c.unreadCount > 0).length,
    ChatFilter.calls: calls.total ?? calls.items.length,
  };

  String get _q => query.trim().toLowerCase();

  List<ChatPreview> get visibleChats => chats.items.where((c) {
    final matchesFilter = switch (filter) {
      ChatFilter.all || ChatFilter.calls => true,
      ChatFilter.unread => c.unreadCount > 0,
    };
    return matchesFilter && (_q.isEmpty || c.name.toLowerCase().contains(_q));
  }).toList();

  List<CallRecord> get visibleCalls => calls.items
      .where((c) => _q.isEmpty || c.callerName.toLowerCase().contains(_q))
      .toList();

  static const Object _keep = Object();

  ChatsState copyWith({
    PagedItems<ChatPreview>? chats,
    PagedItems<CallRecord>? calls,
    bool? isRefreshing,
    Object? error = _keep,
    Object? callsError = _keep,
    ChatFilter? filter,
    bool? isSearching,
    String? query,
  }) => ChatsState(
    chats: chats ?? this.chats,
    calls: calls ?? this.calls,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    error: identical(error, _keep) ? this.error : error as String?,
    callsError: identical(callsError, _keep)
        ? this.callsError
        : callsError as String?,
    filter: filter ?? this.filter,
    isSearching: isSearching ?? this.isSearching,
    query: query ?? this.query,
  );

  @override
  List<Object?> get props => [
    chats,
    calls,
    isRefreshing,
    error,
    callsError,
    filter,
    isSearching,
    query,
  ];
}
