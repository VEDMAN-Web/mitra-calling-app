import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/data/models/chat_preview.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/features/chats/bloc/chats_bloc.dart';

ChatPreview _chat(int i) => ChatPreview(
  id: 'c$i',
  name: 'Chat $i',
  message: 'hi',
  time: '',
  avatar: '',
);

/// Serves [total] chats page by page. With [hold], each request waits
/// until [release] is called.
class _Repo extends Fake implements ChatRepository {
  @override
  Stream<IncomingChatMessage> get incomingMessages => const Stream.empty();

  @override
  Stream<void> get reconnected => const Stream.empty();

  @override
  bool get isLiveConnected => true;

  _Repo(this.total);

  int total;
  bool hold = false;

  /// Served for page 1 instead of the default chats, when set.
  List<ChatPreview>? page1;
  final List<(int, int)> requests = [];
  final List<Completer<void>> _waiting = [];

  void release() {
    for (final c in List.of(_waiting)) {
      c.complete();
    }
    _waiting.clear();
  }

  @override
  Future<List<ChatPreview>> getChats({int page = 1, int limit = 10}) async {
    requests.add((page, limit));
    if (hold) {
      final c = Completer<void>();
      _waiting.add(c);
      await c.future;
    }
    final first = page1;
    if (page == 1 && first != null) return first;
    final start = (page - 1) * limit;
    return [for (var i = start; i < total && i < start + limit; i++) _chat(i)];
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test(
    'first page uses page=1&limit=10, then pages append until done',
    () async {
      final repo = _Repo(25);
      final bloc = ChatsBloc(repository: repo)..add(const ChatsLoaded());
      await _settle();
      expect(repo.requests, [(1, 10)]);
      expect(bloc.state.chats.length, 10);
      expect(bloc.state.hasMore, isTrue);

      bloc.add(const ChatsNextPageRequested());
      await _settle();
      expect(bloc.state.chats.length, 20);
      bloc.add(const ChatsNextPageRequested());
      await _settle();
      expect(bloc.state.chats.map((c) => c.id), [
        for (var i = 0; i < 25; i++) 'c$i',
      ]);
      expect(bloc.state.hasMore, isFalse);

      bloc.add(const ChatsNextPageRequested()); // nothing left: no request
      await _settle();
      expect(repo.requests, [(1, 10), (2, 10), (3, 10)]);
      await bloc.close();
    },
  );

  test('no duplicate requests while a page loads; loader shown', () async {
    final repo = _Repo(30);
    final bloc = ChatsBloc(repository: repo)..add(const ChatsLoaded());
    await _settle();
    repo.hold = true;
    bloc
      ..add(const ChatsNextPageRequested())
      ..add(const ChatsNextPageRequested());
    await _settle();
    expect(bloc.state.isLoadingMore, isTrue);
    repo.release();
    await _settle();
    expect(bloc.state.isLoadingMore, isFalse);
    expect(repo.requests, [(1, 10), (2, 10)]);
    expect(bloc.state.chats.map((c) => c.id).toSet().length, 20);
    await bloc.close();
  });

  test(
    'scrolling to the end during a refresh loads the page after it',
    () async {
      final repo = _Repo(30);
      final bloc = ChatsBloc(repository: repo)..add(const ChatsLoaded());
      await _settle();
      repo.hold = true;
      bloc
        ..add(const ChatsRefreshed())
        ..add(const ChatsNextPageRequested());
      await _settle();
      repo.hold = false;
      repo.release();
      await _settle();
      await _settle();
      expect(repo.requests, [(1, 10), (1, 10), (2, 10)]);
      expect(bloc.state.chats.length, 20);
      await bloc.close();
    },
  );

  test('pull-to-refresh reloads from page 1', () async {
    final repo = _Repo(30);
    final bloc = ChatsBloc(repository: repo)..add(const ChatsLoaded());
    await _settle();
    bloc.add(const ChatsNextPageRequested());
    await _settle();
    expect(bloc.state.page, 2);

    bloc.add(const ChatsRefreshed(fromFirstPage: true));
    await _settle();
    expect(repo.requests.last, (1, 10));
    expect(bloc.state.page, 1);
    expect(bloc.state.chats.length, 10);
    expect(bloc.state.hasMore, isTrue);

    bloc.add(const ChatsNextPageRequested()); // pages load again
    await _settle();
    expect(repo.requests.last, (2, 10));
    expect(bloc.state.chats.length, 20);
    await bloc.close();
  });

  test('a call-log refresh adds the new chat on top, keeps loaded pages, '
      'no duplicates', () async {
    final repo = _Repo(20);
    final bloc = ChatsBloc(repository: repo)..add(const ChatsLoaded());
    await _settle();
    bloc.add(const ChatsNextPageRequested());
    await _settle();
    expect(bloc.state.chats.length, 20);

    // A call created a conversation with a new partner: it is now first.
    repo.page1 = [_chat(99), for (var i = 0; i < 9; i++) _chat(i)];
    bloc.add(const ChatsRefreshed());
    await _settle();
    expect(bloc.state.chats.first.id, 'c99');
    final ids = bloc.state.chats.map((c) => c.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'no duplicate chats');
    expect(bloc.state.page, 2, reason: 'loaded pages stay');
    expect(bloc.state.chats.length, 21);
    await bloc.close();
  });

  test('a page arriving after pull-to-refresh is dropped', () async {
    final repo = _Repo(30);
    final bloc = ChatsBloc(repository: repo)..add(const ChatsLoaded());
    await _settle();
    repo.hold = true;
    bloc.add(const ChatsNextPageRequested());
    await _settle();
    repo.hold = false;
    bloc.add(const ChatsRefreshed(fromFirstPage: true));
    await _settle();
    repo.release(); // old page 2 answers after the refresh
    await _settle();
    expect(bloc.state.page, 1);
    expect(bloc.state.chats.length, 10);
    await bloc.close();
  });
}
