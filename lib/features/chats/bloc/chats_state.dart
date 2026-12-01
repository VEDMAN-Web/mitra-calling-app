part of 'chats_bloc.dart';

enum ChatFilter { all, unread, calls }

class ChatsState extends Equatable {
  const ChatsState({
    this.isLoading = true,
    this.chats = const [],
    this.counts = const {},
    this.filter = ChatFilter.all,
    this.isSearching = false,
    this.query = '',
  });

  final bool isLoading;
  final List<ChatPreview> chats;

  /// Totals shown on the filter chips.
  final Map<ChatFilter, int> counts;
  final ChatFilter filter;
  final bool isSearching;
  final String query;

  List<ChatPreview> get visibleChats {
    final q = query.trim().toLowerCase();
    return chats.where((c) {
      final matchesFilter = switch (filter) {
        ChatFilter.all => true,
        ChatFilter.unread => c.unreadCount > 0,
        ChatFilter.calls => c.isCallRequest,
      };
      return matchesFilter && (q.isEmpty || c.name.toLowerCase().contains(q));
    }).toList();
  }

  ChatsState copyWith({
    bool? isLoading,
    List<ChatPreview>? chats,
    Map<ChatFilter, int>? counts,
    ChatFilter? filter,
    bool? isSearching,
    String? query,
  }) => ChatsState(
    isLoading: isLoading ?? this.isLoading,
    chats: chats ?? this.chats,
    counts: counts ?? this.counts,
    filter: filter ?? this.filter,
    isSearching: isSearching ?? this.isSearching,
    query: query ?? this.query,
  );

  @override
  List<Object?> get props => [
    isLoading,
    chats,
    counts,
    filter,
    isSearching,
    query,
  ];
}
