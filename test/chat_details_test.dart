import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/core/constants/app_colors.dart';
import 'package:mitra_user_app/core/constants/app_dimensions.dart';
import 'package:mitra_user_app/core/media/image_picker_service.dart';
import 'package:mitra_user_app/core/network/api_config.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/widgets/coin_icon.dart';
import 'package:mitra_user_app/core/widgets/pressable_scale.dart';
import 'package:mitra_user_app/data/models/diamond_balance_response.dart';
import 'package:mitra_user_app/data/models/partner_details_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/chat_message.dart';
import 'package:mitra_user_app/data/models/chat_preview.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/data/repositories/safety_repository.dart';
import 'package:mitra_user_app/data/repositories/wallet_repository.dart';
import 'package:mitra_user_app/features/chat_details/bloc/chat_details_bloc.dart';
import 'package:mitra_user_app/features/chat_details/view/chat_details_screen.dart';
import 'package:mitra_user_app/features/home/home_actions.dart';
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';

import 'support/fake_checkout.dart';

/// Server with [total] messages m0 (oldest) .. m{total-1} (newest), paged
/// like the API: page 1 = newest, oldest first within a page.
class _FakeChatRepo implements ChatRepository {
  /// Lets a test push a `message:new` payload (e.g. a received image).
  final incomingController = StreamController<IncomingChatMessage>.broadcast();

  @override
  Stream<IncomingChatMessage> get incomingMessages => incomingController.stream;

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

  /// `.../messages/image` calls (conversation id, image path).
  final List<(String, String)> sentImages = [];
  Completer<void>? sendImageGate;
  ApiException? sendImageError;

  @override
  Future<ChatMessage> sendImageMessage({
    required String conversationId,
    required String imagePath,
  }) async {
    sentImages.add((conversationId, imagePath));
    await sendImageGate?.future;
    final e = sendImageError;
    if (e != null) throw e;
    return ChatMessage(
      id: 'img-${sentImages.length}',
      type: ChatMessageType.image,
      fromMe: true,
      imageUrl: 'https://cdn.test/chat/${sentImages.length}.jpg',
      createdAt: DateTime(2026, 11, 28, 10),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The partner's details (for the header status) and live status events.
class _FakeDiscover extends Fake implements DiscoverRepository {
  bool online = true;
  bool fail = false;
  int detailCalls = 0;
  final status = StreamController<PartnerStatusChange>.broadcast();
  final reconnects = StreamController<void>.broadcast();

  @override
  Stream<PartnerStatusChange> get partnerStatusChanges => status.stream;

  @override
  Stream<void> get reconnected => reconnects.stream;

  @override
  Future<PartnerDetailsResponse> getPartnerDetails(String partnerId) async {
    detailCalls++;
    if (fail) throw const ApiException('Server error');
    return PartnerDetailsResponse(
      profile: ProfileModel(id: partnerId, name: 'Niharika', isOnline: online),
    );
  }
}

/// The diamond balance of the header chip.
class _FakeDiamonds extends Fake implements DiamondRepository {
  int balance = 1250;
  bool fail = false;
  int? _latestBalance;
  final _balanceController = StreamController<int>.broadcast();

  @override
  int? get latestBalance => _latestBalance;

  @override
  Stream<int> get balanceUpdates => _balanceController.stream;

  @override
  void publishBalance(int value) {
    _latestBalance = value;
    _balanceController.add(value);
  }

  @override
  Future<DiamondBalanceResponse> getBalance() async {
    if (fail) throw const ApiException('Server error');
    _latestBalance = balance;
    _balanceController.add(balance);
    return DiamondBalanceResponse(diamondBalance: balance);
  }
}

class _FakeWalletRepo implements WalletRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// For the header's "more" menu (Report / Block), same as Profile Details.
class _FakeSafetyRepository extends Fake implements SafetyRepository {
  final List<String> blockCalls = [];

  @override
  Future<void> blockPartner(String partnerId) async {
    blockCalls.add(partnerId);
  }
}

class _FakeImagePicker extends ImagePickerService {
  _FakeImagePicker({this.path});

  String? path;
  int opened = 0;

  @override
  Future<String?> pickFromGallery() async {
    opened++;
    return path;
  }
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

    test('an image message: type "image", full imageUrl', () {
      final m = ChatMessage.fromJson({
        '_id': 'c',
        'conversationId': 'conv1',
        'senderRole': 'partner',
        'type': 'image',
        'imageUrl':
            'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/chat/1.jpg',
        'createdAt': '2026-12-02T09:50:00.000Z',
      });
      expect(m.type, ChatMessageType.image);
      expect(
        m.imageUrl,
        'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/chat/1.jpg',
      );
      expect(m.fromMe, isFalse);
      expect(m.text, isEmpty);
    });

    test('an image message with a relative imageUrl is resolved', () {
      final m = ChatMessage.fromJson({
        '_id': 'd',
        'senderRole': 'user',
        'type': 'image',
        'imageUrl': '/uploads/chat/2.jpg',
      });
      expect(m.type, ChatMessageType.image);
      expect(m.imageUrl, ApiConfig.resolveUrl('/uploads/chat/2.jpg'));
    });

    test('imageUrl alone (no type) is still read as an image message', () {
      final m = ChatMessage.fromJson({
        '_id': 'e',
        'senderRole': 'user',
        'imageUrl': 'https://cdn.test/x.jpg',
      });
      expect(m.type, ChatMessageType.image);
    });

    test('type "image" with no usable imageUrl: still image (shows the '
        "fallback icon), never a blank text bubble", () {
      for (final json in [
        {'_id': 'f', 'senderRole': 'user', 'type': 'image'},
        {'_id': 'g', 'senderRole': 'user', 'type': 'image', 'imageUrl': ''},
        {'_id': 'h', 'senderRole': 'user', 'type': 'image', 'imageUrl': '  '},
      ]) {
        final m = ChatMessage.fromJson(json);
        expect(m.imageUrl, isNull, reason: '$json');
        expect(m.type, ChatMessageType.image, reason: '$json');
      }
    });

    test('no type and no imageUrl: an ordinary text message', () {
      final m = ChatMessage.fromJson({
        '_id': 'i',
        'senderRole': 'user',
        'text': 'Hi',
      });
      expect(m.type, ChatMessageType.text);
      expect(m.imageUrl, isNull);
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

  group('ChatDetailsBloc: sending an image', () {
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('uploads to the existing conversation; isSendingImage true then '
        'false; the saved image message is shown once', () async {
      final repo = _FakeChatRepo(total: 0)..sendImageGate = Completer<void>();
      final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
        ..add(const ChatDetailsLoaded());
      await settle();
      bloc
        ..add(const ChatDetailsImageSent('/tmp/photo.jpg'))
        ..add(const ChatDetailsImageSent('/tmp/photo.jpg')); // double tap
      await settle();
      expect(bloc.state.isSendingImage, isTrue);
      expect(bloc.state.isSending, isFalse);
      expect(repo.sentImages, [('c1', '/tmp/photo.jpg')]);
      repo.sendImageGate!.complete();
      await settle();
      expect(bloc.state.isSendingImage, isFalse);
      expect(bloc.state.messages, hasLength(1));
      expect(bloc.state.messages.single.type, ChatMessageType.image);
      expect(bloc.state.messages.single.imageUrl, isNotNull);
      expect(bloc.state.sendError, isNull);
      await bloc.close();
    });

    test('the image saved via message:new is not duplicated', () async {
      final repo = _FakeChatRepo(total: 0);
      final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
        ..add(const ChatDetailsLoaded());
      await settle();
      bloc.add(const ChatDetailsImageSent('/tmp/photo.jpg'));
      await settle();
      final saved = bloc.state.messages.single;
      // The server also broadcasts it over message:new; merge() dedupes it.
      bloc.add(
        ChatDetailsMessageReceived(
          IncomingChatMessage(conversationId: 'c1', message: saved),
        ),
      );
      await settle();
      expect(bloc.state.messages, hasLength(1));
      await bloc.close();
    });

    test('failure (oversized / not an image / not a participant): the '
        "server's message, no message added, can retry", () async {
      final repo = _FakeChatRepo(total: 0)
        ..sendImageError = const ApiException('File is too large');
      final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
        ..add(const ChatDetailsLoaded());
      await settle();
      bloc.add(const ChatDetailsImageSent('/tmp/big.jpg'));
      await settle();
      expect(bloc.state.isSendingImage, isFalse);
      expect(bloc.state.messages, isEmpty);
      expect(bloc.state.sendError, 'File is too large');
      repo.sendImageError = null;
      bloc.add(const ChatDetailsImageSent('/tmp/big.jpg'));
      await settle();
      expect(bloc.state.messages, hasLength(1));
      await bloc.close();
    });

    test('no conversation yet: a clear message, nothing is uploaded', () async {
      final repo = _FakeChatRepo(total: 0);
      final bloc = ChatDetailsBloc(
        repository: repo,
        conversationId: '',
        partnerId: 'p9',
      )..add(const ChatDetailsLoaded());
      await settle();
      bloc.add(const ChatDetailsImageSent('/tmp/photo.jpg'));
      await settle();
      expect(repo.sentImages, isEmpty);
      expect(
        bloc.state.sendError,
        'Send a text message first to start this chat.',
      );
      await bloc.close();
    });

    test(
      'sending text and an image at once: the second request waits',
      () async {
        final repo = _FakeChatRepo(total: 0)..sendGate = Completer<void>();
        final bloc = ChatDetailsBloc(repository: repo, conversationId: 'c1')
          ..add(const ChatDetailsLoaded());
        await settle();
        bloc.add(const ChatDetailsMessageSent('Hi'));
        await settle();
        expect(bloc.state.isSending, isTrue);
        bloc.add(const ChatDetailsImageSent('/tmp/photo.jpg'));
        await settle();
        expect(repo.sentImages, isEmpty, reason: 'a text send is in flight');
        repo.sendGate!.complete();
        await settle();
        expect(bloc.state.isSending, isFalse);
        bloc.add(const ChatDetailsImageSent('/tmp/photo.jpg'));
        await settle();
        expect(repo.sentImages, [('c1', '/tmp/photo.jpg')]);
        await bloc.close();
      },
    );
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

    late _FakeDiscover discover;
    late _FakeDiamonds diamonds;
    late _FakeSafetyRepository safety;

    Future<void> pump(
      WidgetTester tester,
      _FakeChatRepo repo, {
      bool online = true,
      ImagePickerService? picker,
      HomeActions? homeActions,
    }) async {
      discover = _FakeDiscover()..online = online;
      diamonds = _FakeDiamonds();
      safety = _FakeSafetyRepository();
      addTearDown(discover.status.close);
      addTearDown(discover.reconnects.close);
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ChatRepository>.value(value: repo),
            RepositoryProvider<DiscoverRepository>.value(value: discover),
            RepositoryProvider<DiamondRepository>.value(value: diamonds),
            RepositoryProvider<PaymentCheckout>.value(value: FakeCheckout()),
            RepositoryProvider<ImagePickerService>.value(
              value: picker ?? _FakeImagePicker(),
            ),
            RepositoryProvider<SafetyRepository>.value(value: safety),
            RepositoryProvider<HomeActions>.value(
              value: homeActions ?? HomeActions(),
            ),
          ],
          child: BlocProvider(
            create: (_) => WalletBloc(repository: _FakeWalletRepo()),
            child: const MaterialApp(home: ChatDetailsScreen(chat: chat)),
          ),
        ),
      );
    }

    testWidgets(
      'header: Online (green), the diamond balance, and the More icon',
      (tester) async {
        final repo = _FakeChatRepo(total: 1);
        await pump(tester, repo);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chat-status')), findsOneWidget);
        expect(find.text('Online'), findsOneWidget);
        expect(find.text('Offline'), findsNothing);
        final dot = tester.widget<Container>(
          find.byKey(const ValueKey('chat-status-dot')),
        );
        expect((dot.decoration! as BoxDecoration).color, AppColors.online);
        expect(discover.detailCalls, 1, reason: 'one details request');
        // The diamond chip shows the diamond balance (with the diamond icon).
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('chat-diamonds')),
            matching: find.text('1,250'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('chat-diamonds')),
            matching: find.byType(CoinIcon),
          ),
          findsOneWidget,
        );
        // The More (three-dot) icon, same as Profile Details' header menu.
        expect(find.byKey(const ValueKey('chat-more')), findsOneWidget);
        expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);
        // The More icon ends at the header card's right padding (10 px margin,
        // the card's 1.2 px border, 6 px padding): no empty space.
        final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(
          tester.getRect(find.byKey(const ValueKey('chat-more'))).right,
          closeTo(screen.width - 17.2, 0.5),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the more button opens Report / Block for this partner', (
      tester,
    ) async {
      final repo = _FakeChatRepo(total: 1);
      await pump(tester, repo);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('chat-more')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('partner-safety-sheet')),
        findsOneWidget,
      );
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('Block'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('partner-safety-report')));
      await tester.pumpAndSettle();
      expect(find.text('Report Niharika?'), findsOneWidget);
    });

    testWidgets('the more button: Block confirms and calls the API', (
      tester,
    ) async {
      final repo = _FakeChatRepo(total: 1);
      await pump(tester, repo);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('chat-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('partner-safety-block')));
      await tester.pumpAndSettle();
      expect(find.text('Block Niharika?'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('block-partner-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(safety.blockCalls, ['p1']);
      // Success toast shown, before it (and the dialog's close animation)
      // finish settling.
      expect(find.text('Niharika is blocked'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('header: Offline (grey)', (tester) async {
      final repo = _FakeChatRepo(total: 1);
      await pump(tester, repo, online: false);
      await tester.pumpAndSettle();
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Online'), findsNothing);
      final dot = tester.widget<Container>(
        find.byKey(const ValueKey('chat-status-dot')),
      );
      expect((dot.decoration! as BoxDecoration).color, AppColors.offline);
    });

    testWidgets('header: the status follows live events, only for this '
        'partner', (tester) async {
      final repo = _FakeChatRepo(total: 1);
      await pump(tester, repo);
      await tester.pumpAndSettle();
      expect(find.text('Online'), findsOneWidget);
      discover.status.add(
        const PartnerStatusChange(partnerId: 'p1', isOnline: false),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline'), findsOneWidget);
      discover.status.add(
        const PartnerStatusChange(partnerId: 'someone-else', isOnline: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline'), findsOneWidget);
      discover.status.add(
        const PartnerStatusChange(partnerId: 'p1', isOnline: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Online'), findsOneWidget);
      // After a reconnect the status is read again from the API.
      discover.online = false;
      discover.reconnects.add(null);
      await tester.pumpAndSettle();
      expect(discover.detailCalls, 2);
      expect(find.text('Offline'), findsOneWidget);
    });

    testWidgets('header fits a narrow (320 px) screen with a long name', (
      tester,
    ) async {
      final repo = _FakeChatRepo(total: 1);
      await pump(tester, repo);
      tester.view.physicalSize = const Size(960, 2000); // 320 x 667 logical
      await tester.pumpAndSettle();
      expect(find.text('Online'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-diamonds')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'no overflow');
    });

    testWidgets('header: no status shown when the API fails; chat and the '
        'diamonds still work', (tester) async {
      final repo = _FakeChatRepo(total: 2);
      await tester.runAsync(() async {});
      discover = _FakeDiscover()..fail = true;
      diamonds = _FakeDiamonds()..fail = true;
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ChatRepository>.value(value: repo),
            RepositoryProvider<DiscoverRepository>.value(value: discover),
            RepositoryProvider<DiamondRepository>.value(value: diamonds),
            RepositoryProvider<PaymentCheckout>.value(value: FakeCheckout()),
          ],
          child: BlocProvider(
            create: (_) => WalletBloc(repository: _FakeWalletRepo()),
            child: const MaterialApp(home: ChatDetailsScreen(chat: chat)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-status')), findsNothing);
      expect(find.byKey(const ValueKey('chat-status-dot')), findsNothing);
      expect(find.text('Message 0'), findsOneWidget, reason: 'chat loads');
      expect(find.byKey(const ValueKey('chat-diamonds')), findsOneWidget);
      expect(tester.takeException(), isNull);
      addTearDown(discover.status.close);
      addTearDown(discover.reconnects.close);
    });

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

    final preview = find.byKey(const ValueKey('chat-photo-preview'));

    testWidgets('attach image: picks, uploads, shows the bubble; message '
        'text and the attach button are unaffected', (tester) async {
      final file = File('${Directory.systemTemp.path}/mitra_chat_pick.png')
        ..writeAsBytesSync([137, 80, 78, 71, 13, 10, 26, 10]);
      addTearDown(() {
        try {
          file.deleteSync();
        } on FileSystemException {
          // Still open on Windows; the OS temp folder cleans it up.
        }
      });
      final picker = _FakeImagePicker(path: file.path);
      final repo = _FakeChatRepo(total: 0)..sendImageGate = Completer<void>();
      await pump(tester, repo, picker: picker);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-attach-image')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('chat-attach-image')));
      await tester.pump();
      expect(picker.opened, 1);
      // It waits in the bar first.
      expect(preview, findsOneWidget);
      expect(repo.sentImages, isEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pump();
      expect(repo.sentImages, [('c1', file.path)]);
      // A spinner replaces the icon while it uploads; the Send button is
      // disabled meanwhile too (one upload / send at a time).
      expect(
        find.byKey(const ValueKey('chat-attach-image-icon')),
        findsNothing,
      );
      final sendButton = tester.widget<PressableScale>(
        find.byKey(const ValueKey('chat-send')),
      );
      expect(sendButton.onTap, isNull);
      repo.sendImageGate!.complete();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('chat-attach-image-icon')),
        findsOneWidget,
      );
      // The saved photo's bubble is now in the list.
      expect(find.byKey(const ValueKey('chat-image-img-1')), findsOneWidget);
      expect(preview, findsNothing);
      expect(repo.sent, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a picked photo can be taken out again', (tester) async {
      final repo = _FakeChatRepo(total: 0);
      await pump(tester, repo, picker: _FakeImagePicker(path: '/x/photo.png'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-attach-image')));
      await tester.pumpAndSettle();
      expect(preview, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-photo-remove')));
      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pumpAndSettle();
      expect(repo.sentImages, isEmpty);
      expect(repo.sent, isEmpty);
    });

    testWidgets('a photo with a message: both are sent, the photo first', (
      tester,
    ) async {
      final repo = _FakeChatRepo(total: 0);
      await pump(tester, repo, picker: _FakeImagePicker(path: '/x/photo.png'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-attach-image')));
      await tester.pumpAndSettle();
      expect(find.text('Add a message (optional)'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('chat-input')),
        'Look at this',
      );
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pumpAndSettle();
      expect(repo.sentImages, [('c1', '/x/photo.png')]);
      expect(repo.sent, hasLength(1));
      expect(preview, findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('chat-input')))
            .controller!
            .text,
        isEmpty,
      );
    });

    testWidgets('cancelling the gallery sends nothing', (tester) async {
      final repo = _FakeChatRepo(total: 0);
      await pump(tester, repo, picker: _FakeImagePicker());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-attach-image')));
      await tester.pumpAndSettle();
      expect(repo.sentImages, isEmpty);
    });

    testWidgets('no conversation yet: attaching an image shows the message, '
        'uploads nothing', (tester) async {
      final repo = _FakeChatRepo(total: 0);
      final file = File('${Directory.systemTemp.path}/mitra_chat_pick2.png')
        ..writeAsBytesSync([137, 80, 78, 71, 13, 10, 26, 10]);
      addTearDown(() {
        try {
          file.deleteSync();
        } on FileSystemException {
          // Still open on Windows; the OS temp folder cleans it up.
        }
      });
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      final discoverNoConvo = _FakeDiscover();
      final diamondsNoConvo = _FakeDiamonds();
      addTearDown(discoverNoConvo.status.close);
      addTearDown(discoverNoConvo.reconnects.close);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ChatRepository>.value(value: repo),
            RepositoryProvider<DiscoverRepository>.value(
              value: discoverNoConvo,
            ),
            RepositoryProvider<DiamondRepository>.value(value: diamondsNoConvo),
            RepositoryProvider<PaymentCheckout>.value(value: FakeCheckout()),
            RepositoryProvider<ImagePickerService>.value(
              value: _FakeImagePicker(path: file.path),
            ),
          ],
          child: BlocProvider(
            create: (_) => WalletBloc(repository: _FakeWalletRepo()),
            child: const MaterialApp(
              // No conversation id yet (opened from Profile Details).
              home: ChatDetailsScreen(
                chat: ChatPreview(
                  id: '',
                  partnerId: 'p9',
                  name: 'Riya',
                  message: '',
                  time: '',
                  avatar: '',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-attach-image')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pumpAndSettle();
      expect(repo.sentImages, isEmpty);
      // The photo stays in the bar for the next try.
      expect(preview, findsOneWidget);
      expect(
        find.text('Send a text message first to start this chat.'),
        findsOneWidget,
      );
    });

    testWidgets('a received image renders as a bubble; tap opens it full '
        'screen, close returns to the chat', (tester) async {
      final repo = _FakeChatRepo(total: 0);
      await pump(tester, repo);
      await tester.pumpAndSettle();
      repo.incomingController.add(
        IncomingChatMessage(
          conversationId: 'c1',
          message: const ChatMessage(
            id: 'in-1',
            type: ChatMessageType.image,
            fromMe: false,
            imageUrl: 'https://cdn.test/received.jpg',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-image-in-1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-image-in-1')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-image-view-close')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(find.byKey(const ValueKey('chat-image-in-1')), findsOneWidget);
    });

    testWidgets('a sent (fromMe) image renders the same way as a received '
        'one', (tester) async {
      final repo = _FakeChatRepo(total: 0);
      await pump(tester, repo);
      await tester.pumpAndSettle();
      repo.incomingController.add(
        IncomingChatMessage(
          conversationId: 'c1',
          message: const ChatMessage(
            id: 'out-1',
            type: ChatMessageType.image,
            fromMe: true,
            imageUrl: 'https://cdn.test/sent.jpg',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-image-out-1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-image-out-1')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('a broken / missing image URL shows a clear "unavailable" '
        'state in the bubble, not the plain URL text, and the message '
        'list is unaffected', (tester) async {
      final repo = _FakeChatRepo(total: 2); // text + call messages, unchanged
      await pump(tester, repo);
      await tester.pumpAndSettle();
      // A URL that cannot resolve (simulates a failed load).
      repo.incomingController.add(
        IncomingChatMessage(
          conversationId: 'c1',
          message: const ChatMessage(
            id: 'broken-1',
            type: ChatMessageType.image,
            fromMe: false,
            imageUrl: 'https://nope.invalid/x.jpg',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-image-broken-1')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('chat-image-unavailable')),
        findsOneWidget,
      );
      expect(find.text('Image unavailable'), findsOneWidget);
      expect(find.text('https://nope.invalid/x.jpg'), findsNothing);
      // Existing text / call bubbles are untouched.
      expect(find.text('Message 0'), findsOneWidget);
      expect(find.text('Video call · 0:42'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // No crash opening / closing the full view for a broken image either.
      await tester.tap(find.byKey(const ValueKey('chat-image-broken-1')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(
        find.byKey(const ValueKey('chat-image-unavailable')),
        findsWidgets,
      );
      await tester.tap(find.byKey(const ValueKey('chat-image-view-close')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('no imageUrl at all (type "image" without one): the '
        'unavailable state, tapping opens nothing', (tester) async {
      final repo = _FakeChatRepo(total: 0);
      await pump(tester, repo);
      await tester.pumpAndSettle();
      repo.incomingController.add(
        const IncomingChatMessage(
          conversationId: 'c1',
          message: ChatMessage(
            id: 'no-url-1',
            type: ChatMessageType.image,
            fromMe: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('chat-image-unavailable')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('chat-image-no-url-1')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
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
