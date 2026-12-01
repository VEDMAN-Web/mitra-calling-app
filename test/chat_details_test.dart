import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/chat_message.dart';
import 'package:mitra_user_app/data/models/chat_preview.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/data/repositories/wallet_repository.dart';
import 'package:mitra_user_app/features/chat_details/bloc/chat_details_bloc.dart';
import 'package:mitra_user_app/features/chat_details/view/chat_details_screen.dart';
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';

/// Server with [total] messages m0 (oldest) .. m{total-1} (newest), paged
/// like the API: page 1 = newest, oldest first within a page.
class _FakeChatRepo implements ChatRepository {
  @override
  Stream<IncomingChatMessage> get incomingMessages => const Stream.empty();

  @override
  Stream<void> get reconnected => const Stream.empty();

  @override
  bool get isLiveConnected => true;

  _FakeChatRepo({this.total = 0});

  int total;
  final List<(String, int, int)> calls = [];
  ApiException? error;
  Completer<void>? gate;

  ChatMessage message(int i) => ChatMessage(
    id: 'm$i',
    type: i.isEven ? ChatMessageType.text : ChatMessageType.call,
    fromMe: i % 3 != 0,
    text: 'Message $i',
    callStatus: i % 4 == 1 ? 'answered' : 'declined',
    callSeconds: 42,
    createdAt: DateTime(2026, 11, 28, 9).add(Duration(minutes: i)),
  );

  @override
  Future<ChatMessagesResponse> getMessages(
    String conversationId, {
    int page = 1,
    int limit = 30,
  }) async {
    calls.add((conversationId, page, limit));
    await gate?.future;
    final e = error;
    if (e != null) throw e;
    final end = total - (page - 1) * limit;
    final start = (end - limit).clamp(0, total);
    return ChatMessagesResponse(
      page: page,
      limit: limit,
      messages: [for (var i = start; i < end; i++) message(i)],
    );
  }

  /// `message:send` calls (conversation id, text).
  final List<(String, String)> sent = [];
  Completer<void>? sendGate;
  ApiException? sendError;

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String text,
  }) async {
    sent.add((conversationId, text));
    await sendGate?.future;
    final e = sendError;
    if (e != null) throw e;
    return ChatMessage(
      id: 'sent-${sent.length}',
      type: ChatMessageType.text,
      fromMe: true,
      text: text,
      createdAt: DateTime(2026, 11, 28, 10),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWalletRepo implements WalletRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('ChatMessage parsing', () {
    test('call and text messages from the API', () {
      final r = ChatMessagesResponse.fromJson({
        'page': 1,
        'limit': 30,
        'messages': [
          {
            'call': {'status': 'declined'},
            '_id': 'a',
            'senderRole': 'user',
            'type': 'call',
            'createdAt': '2026-11-28T09:21:25.934Z',
          },
          {
            '_id': 'b',
            'senderRole': 'partner',
            'type': 'text',
            'text': 'Hello',
            'createdAt': '2026-11-28T09:22:00.000Z',
          },
        ],
      });
      expect(r.messages.length, 2);
      expect(r.hasMore, isFalse);
      expect(r.messages[0].type, ChatMessageType.call);
      expect(r.messages[0].callStatus, 'declined');
      expect(r.messages[0].fromMe, isTrue);
      expect(r.messages[1].type, ChatMessageType.text);
      expect(r.messages[1].text, 'Hello');
      expect(r.messages[1].fromMe, isFalse);
    });
  });

  group('ChatDetailsBloc', () {
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('loads page 1 with the conversation id and limit 30', () async {
      final repo = _FakeChatRepo(total: 5);
      final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
        ..add(const ChatDetailsLoaded());
      await settle();
      expect(repo.calls, [('c1', 1, 30)]);
      expect(bloc.state.status, ChatDetailsStatus.success);
      expect(bloc.state.messages.map((m) => m.id), [
        'm0',
        'm1',
        'm2',
        'm3',
        'm4',
      ]);
      expect(bloc.state.hasMore, isFalse);
      // Nothing older: no request.
      bloc.add(const ChatDetailsOlderRequested());
      await settle();
      expect(repo.calls.length, 1);
      await bloc.close();
    });

    test('older pages are prepended in order, without duplicates, and '
        'never requested twice at once', () async {
      final repo = _FakeChatRepo(total: 70);
      final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
        ..add(const ChatDetailsLoaded());
      await settle();
      expect(bloc.state.messages.first.id, 'm40');
      expect(bloc.state.messages.last.id, 'm69');
      expect(bloc.state.hasMore, isTrue);

      // A new message arrived meanwhile: page 2 now overlaps page 1.
      repo
        ..total = 71
        ..gate = Completer<void>();
      bloc
        ..add(const ChatDetailsOlderRequested())
        ..add(const ChatDetailsOlderRequested()); // ignored: one in flight
      await settle();
      expect(bloc.state.isLoadingMore, isTrue);
      repo.gate!.complete();
      await settle();
      expect(repo.calls, [('c1', 1, 30), ('c1', 2, 30)]);
      final ids = bloc.state.messages.map((m) => m.id).toList();
      expect(ids.toSet().length, ids.length, reason: 'no duplicates');
      expect(ids.first, 'm11');
      expect(ids.last, 'm69');
      for (var i = 1; i < bloc.state.messages.length; i++) {
        expect(
          bloc.state.messages[i].createdAt!.isAfter(
            bloc.state.messages[i - 1].createdAt!,
          ),
          isTrue,
        );
      }

      repo.gate = null;
      bloc.add(const ChatDetailsOlderRequested()); // page 3: m0..m10
      await settle();
      expect(bloc.state.messages.first.id, 'm0');
      expect(bloc.state.messages.length, 70);
      expect(bloc.state.hasMore, isFalse);
      await bloc.close();
    });

    test('first-load error, then Retry', () async {
      final repo = _FakeChatRepo(total: 3)
        ..error = const ApiException('No internet connection.');
      final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
        ..add(const ChatDetailsLoaded());
      await settle();
      expect(bloc.state.status, ChatDetailsStatus.failure);
      expect(bloc.state.errorMessage, 'No internet connection.');
      repo.error = null;
      bloc.add(const ChatDetailsLoaded());
      await settle();
      expect(bloc.state.status, ChatDetailsStatus.success);
      expect(bloc.state.messages.length, 3);
      await bloc.close();
    });

    test('older page error keeps the list and can be retried', () async {
      final repo = _FakeChatRepo(total: 40);
      final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
        ..add(const ChatDetailsLoaded());
      await settle();
      repo.error = const ApiException('Timeout');
      bloc.add(const ChatDetailsOlderRequested());
      await settle();
      expect(bloc.state.loadMoreFailed, isTrue);
      expect(bloc.state.messages.length, 30);
      repo.error = null;
      bloc.add(const ChatDetailsOlderRequested());
      await settle();
      expect(bloc.state.loadMoreFailed, isFalse);
      expect(bloc.state.messages.length, 40);
      await bloc.close();
    });
  });

  group('Chat Details screen', () {
    const chat = ChatPreview(
      id: 'c1',
      partnerId: 'p1',
      name: 'Niharika',
      message: '',
      time: '',
      avatar: '',
    );

    Future<void> pump(WidgetTester tester, _FakeChatRepo repo) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepositoryProvider<ChatRepository>.value(
          value: repo,
          child: BlocProvider(
            create: (_) => WalletBloc(repository: _FakeWalletRepo()),
            child: const MaterialApp(home: ChatDetailsScreen(chat: chat)),
          ),
        ),
      );
    }

    testWidgets('shows the header, messages, rate and the message field', (
      tester,
    ) async {
      final repo = _FakeChatRepo(total: 3);
      await pump(tester, repo);
      expect(find.byKey(const ValueKey('chat-messages-loading')), findsOne);
      await tester.pumpAndSettle();
      expect(repo.calls, [('c1', 1, 30)]);
      expect(find.text('Niharika'), findsOneWidget);
      expect(find.text('Message 0'), findsOneWidget);
      expect(find.text('Video call · 0:42'), findsOneWidget); // m1
      expect(find.text('Message 2'), findsOneWidget);
      expect(find.text('9:00 AM'), findsOneWidget);
      expect(find.text('2,100 / Min'), findsOneWidget);
      expect(find.text('Unlock Chat'), findsNothing);
      expect(find.byKey(const ValueKey('chat-input')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-send')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no Unlock Chat; type and Send: message:send, shown, '
        'field cleared', (tester) async {
      final repo = _FakeChatRepo(total: 0);
      await pump(tester, repo);
      await tester.pumpAndSettle();
      expect(find.text('Unlock Chat'), findsNothing);
      // Nothing typed: nothing sent.
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pump();
      expect(repo.sent, isEmpty);
      await tester.enterText(
        find.byKey(const ValueKey('chat-input')),
        ' Hello Niharika ',
      );
      repo.sendGate = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pump();
      expect(repo.sent, [('c1', 'Hello Niharika')]);
      // Waiting for the ack: a spinner, and a second tap sends nothing.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('chat-send')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pump();
      expect(repo.sent, hasLength(1));
      repo.sendGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Hello Niharika'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('chat-input')),
      );
      expect(field.controller!.text, isEmpty);
    });

    testWidgets('failed send keeps the text and shows the error', (
      tester,
    ) async {
      final repo = _FakeChatRepo(total: 0)
        ..sendError = const ApiException('Message could not be delivered');
      await pump(tester, repo);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('chat-input')), 'Hi');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(repo.sent, [('c1', 'Hi')]);
      expect(find.text('Message could not be delivered'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('chat-input')),
      );
      expect(field.controller!.text, 'Hi');
    });

    testWidgets('empty and error states', (tester) async {
      final repo = _FakeChatRepo()
        ..error = const ApiException('No internet connection.');
      await pump(tester, repo);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-messages-error')), findsOne);
      repo.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-messages-empty')), findsOne);
      expect(find.text('No messages yet'), findsOneWidget);
    });

    testWidgets('scrolling up loads older pages once each', (tester) async {
      final repo = _FakeChatRepo(total: 75);
      await pump(tester, repo);
      await tester.pumpAndSettle();
      expect(find.text('Message 74'), findsOneWidget); // newest at bottom
      expect(repo.calls.length, 1);

      for (var i = 0; i < 12; i++) {
        await tester.drag(
          find.byKey(const ValueKey('chat-messages')),
          const Offset(0, 600),
        );
        await tester.pumpAndSettle();
      }
      expect(repo.calls, [('c1', 1, 30), ('c1', 2, 30), ('c1', 3, 30)]);
      expect(find.text('Message 0'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-older-loader')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
