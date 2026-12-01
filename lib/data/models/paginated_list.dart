import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

/// One page from a paginated list endpoint.
class PaginatedList<T> extends Equatable {
  const PaginatedList({
    required this.items,
    required this.page,
    required this.limit,
    this.total,
  });

  /// Parses `{page, limit, total?, <itemsKey>: [...]}`.
  factory PaginatedList.fromJson(
    Object? body, {
    required String itemsKey,
    required T Function(Map<String, dynamic>) itemFromJson,
    int fallbackPage = 1,
    int fallbackLimit = 20,
  }) {
    final json = Json.map(body);
    final raw = json[itemsKey] ?? json['items'] ?? json['data'];
    return PaginatedList(
      items: Json.list(raw).map((e) => itemFromJson(Json.map(e))).toList(),
      page: Json.integer(json['page']) ?? fallbackPage,
      limit: Json.integer(json['limit']) ?? fallbackLimit,
      total: Json.integer(json['total']),
    );
  }

  final List<T> items;
  final int page;
  final int limit;
  final int? total;

  bool get hasMore =>
      total != null ? page * limit < total! : items.length >= limit;

  @override
  List<Object?> get props => [items, page, limit, total];
}

/// Accumulated pages of a list, as held in bloc state.
class PagedItems<T> extends Equatable {
  const PagedItems({
    this.items = const [],
    this.page = 0,
    this.total,
    this.hasMore = true,
    this.isLoadingMore = false,
  });

  final List<T> items;

  /// Last page loaded (0 before the first load).
  final int page;
  final int? total;
  final bool hasMore;
  final bool isLoadingMore;

  int get nextPage => page + 1;
  bool get canLoadMore => hasMore && !isLoadingMore && page > 0;

  /// Adds [result]; [reset] replaces what was loaded (first page/refresh).
  PagedItems<T> withPage(PaginatedList<T> result, {bool reset = false}) =>
      PagedItems(
        items: reset ? result.items : [...items, ...result.items],
        page: result.page,
        total: result.total ?? total,
        hasMore: result.hasMore && result.items.isNotEmpty,
      );

  /// The same pages with [newItems] in place of the loaded items, e.g.
  /// after a live update.
  PagedItems<T> withItems(List<T> newItems) => PagedItems(
    items: newItems,
    page: page,
    total: total,
    hasMore: hasMore,
    isLoadingMore: isLoadingMore,
  );

  PagedItems<T> loadingMore(bool value) => PagedItems(
    items: items,
    page: page,
    total: total,
    hasMore: hasMore,
    isLoadingMore: value,
  );

  @override
  List<Object?> get props => [items, page, total, hasMore, isLoadingMore];
}
