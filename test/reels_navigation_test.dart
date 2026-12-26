import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mitra_user_app/app.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/config/startup_popups.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/core/router/app_router.dart';
import 'package:mitra_user_app/core/widgets/avatar_image.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/data/repositories/permission_repository.dart';
import 'package:mitra_user_app/data/repositories/profile_repository.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/data/repositories/safety_repository.dart';
import 'package:mitra_user_app/data/repositories/wallet_repository.dart';
import 'package:mitra_user_app/features/home/home_actions.dart';
import 'package:mitra_user_app/features/home/view/home_screen.dart';
import 'package:mitra_user_app/features/real_call/view/real_call_screen.dart';
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';
import 'support/fake_checkout.dart';
import 'support/fake_video_platform.dart';

class _Api extends Fake implements ApiService {
  final List<String> posts = [];
  final List<Object?> eligibilityBodies = [];
  final List<String> favoritePaths = [];
  bool hasEnoughDiamonds = true;

  /// Conversations that started after Home opened.
  final List<Map<String, dynamic>> newChats = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    if (path == '/api/discover') {
      return const ApiResponse(
        statusCode: 200,
        data: {
          'profiles': [
            {
              'id': 'p1',
              'name': 'Aanya',
              'age': 24,
              'avatarUrl': '/a1.jpg',
              'isOnline': true,
              'isVip': false,
              'isReal': true,
            },
            {
              'id': 'p2',
              'name': 'Bela',
              'age': 25,
              'avatarUrl': '/a2.jpg',
              'isOnline': false,
              'isVip': false,
              'isReal': true,
            },
          ],
          'hasMore': false,
        },
      );
    }
    if (path == '/api/discover/reels') {
      return const ApiResponse(
        statusCode: 200,
        data: {
          'reels': [
            {
              'partnerId': 'p1',
              'name': 'Aanya',
              'age': 24,
              'avatarUrl': '/a1.jpg',
              'reelUrl': 'https://example.com/r1.mp4',
              'reelIndex': 0,
              'isFavorited': false,
            },
            {
              'partnerId': 'p2',
              'name': 'Bela',
              'age': 25,
              'avatarUrl': '/a2.jpg',
              'reelUrl': 'https://example.com/r2.mp4',
              'reelIndex': 0,
              'isFavorited': false,
            },
          ],
          'hasMore': false,
        },
      );
    }
    if (path == '/api/chats') {
      return ApiResponse(
        statusCode: 200,
        data: {
          'conversations': [
            {
              'id': 'conv1',
              'other': {'id': 'p1', 'name': 'Aanya', 'avatarUrl': '/a1.jpg'},
              'lastMessage': 'Hey from Aanya',
            },
            {
              'id': 'conv2',
              'other': {'id': 'p2', 'name': 'Bela', 'avatarUrl': '/a2.jpg'},
              'lastMessage': 'Hey from Bela',
            },
            ...newChats,
          ],
        },
      );
    }
    if (path == '/api/chats/conv1/messages') {
      return const ApiResponse(
        statusCode: 200,
        data: {
          'messages': [
            {
              '_id': 'm1',
              'text': 'Hello from reel chat',
              'chatRole': 'partner',
              'createdAt': '2026-12-17T10:00:00.000Z',
            },
          ],
          'hasMore': false,
        },
      );
    }
    if (path == '/api/chats/conv2/messages') {
      return const ApiResponse(
        statusCode: 200,
        data: {
          'messages': [
            {
              '_id': 'm2',
              'text': 'Hello from Bela notification',
              'chatRole': 'partner',
              'createdAt': '2026-12-17T10:00:00.000Z',
            },
          ],
          'hasMore': false,
        },
      );
    }
    if (path == '/api/discover/p1' || path == '/api/discover/p2') {
      return ApiResponse(
        statusCode: 200,
        data: {
          'id': path.endsWith('p1') ? 'p1' : 'p2',
          'name': path.endsWith('p1') ? 'Aanya' : 'Bela',
          'isOnline': path.endsWith('p1'),
        },
      );
    }
    if (path == '/api/diamonds/balance') {
      return const ApiResponse(statusCode: 200, data: {'diamondBalance': 100});
    }
    if (path == '/api/diamonds/packages') {
      return const ApiResponse(statusCode: 200, data: {'packages': []});
    }
    if (path == '/api/users/me') {
      return const ApiResponse(
        statusCode: 200,
        data: {'_id': 'u1', 'name': 'User 1', 'isGuest': true},
      );
    }
    return const ApiResponse(statusCode: 200, data: {});
  }

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add(path);
    if (path.endsWith('/favorite')) {
      favoritePaths.add(path);
      return const ApiResponse(statusCode: 200, data: {'isFavorited': true});
    }
    if (path == '/api/calls/check-eligibility') {
      eligibilityBodies.add(data);
      return ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': hasEnoughDiamonds},
      );
    }
    if (path == '/api/chats/message') {
      return const ApiResponse(
        statusCode: 201,
        data: {
          'conversationId': 'conv1',
          'message': {
            '_id': 'm_fake',
            'text': 'Hey',
            'chatRole': 'partner',
            'createdAt': '2026-12-17T10:00:00.000Z',
          },
        },
      );
    }
    return const ApiResponse(statusCode: 200, data: {'success': true});
  }
}

class _CallEngine implements RealCallEngine {
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  @override
  Future<void> dispose() => _events.close();

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async {}

  @override
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  }) async {}

  @override
  Future<void> leave() async {}

  @override
  Future<void> leaveViewer() async {}

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> setMuted(bool muted) async {}

  @override
  Future<void> setRemoteAudioMuted(bool muted) async {}

  @override
  Future<void> switchCamera() async {}
  @override
  Future<void> setVideoEnabled(bool enabled) async {}
}

Future<({SharedPreferences prefs, _Api api, ChatSocketService socket})>
_pumpHome(
  WidgetTester tester, {
  bool messageNotifications = false,
  _Transport? transport,
}) async {
  FakeVideoPlatform.install();
  SharedPreferences.setMockInitialValues({'permission_flow_completed': true});
  final prefs = await SharedPreferences.getInstance();
  final tokens = TokenManager(prefs);
  await tokens.saveSession(token: 'jwt', userId: '6b0e9809f4645b4a7d3ae166', isGuest: true);
  final api = _Api();
  final socket = ChatSocketService(
    tokenManager: tokens,
    transportFactory: transport == null ? null : (_, _) => transport,
  );

  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: tokens),
        RepositoryProvider<ApiService>.value(value: api),
        RepositoryProvider.value(value: socket),
        RepositoryProvider(
          create: (_) => PermissionRepository(
            service: PermissionService(),
            prefs: prefs,
          ),
        ),
        RepositoryProvider(
          create: (_) => DiscoverRepository(apiService: api, socket: socket),
        ),
        RepositoryProvider(
          create: (_) => FreeCallRepository(prefs: prefs),
        ),
        RepositoryProvider.value(
          value: StartupPopups(
            showPurchaseDialog: false,
            messageNotifications: messageNotifications,
            recordedCalls: false,
          ),
        ),
        RepositoryProvider(create: (_) => HomeActions()),
        RepositoryProvider(
          create: (_) => RealCallRepository(socket: socket, tokenManager: tokens),
        ),
        RepositoryProvider<RealCallEngine>.value(value: _CallEngine()),
        RepositoryProvider(
          create: (_) => ChatRepository(apiService: api, socket: socket),
        ),
        RepositoryProvider(
          create: (_) => ProfileRepository(apiService: api),
        ),
        RepositoryProvider(
          create: (_) => DiamondRepository(apiService: api),
        ),
        RepositoryProvider<PaymentCheckout>(
          create: (_) => FakeCheckout(),
        ),
        RepositoryProvider(
          create: (_) => SafetyRepository(apiService: api),
        ),
        RepositoryProvider(
          create: (_) => WalletRepository(apiService: api),
        ),
      ],
      child: BlocProvider(
        create: (ctx) => WalletBloc(repository: ctx.read<WalletRepository>()),
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          home: const HomeScreen(),
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  return (prefs: prefs, api: api, socket: socket);
}

class _Transport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      (handlers[event] ??= []).add(handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {}

  @override
  void connect() {}

  @override
  void dispose() {}

  void server(String event, [Object? data]) {
    if (event == 'connect') _connected = true;
    for (final h in [...?handlers[event]]) {
      h(data);
    }
  }
}

void main() {
  testWidgets('Reels never end, and a double tap marks as favourite', (
    tester,
  ) async {
    final h = await _pumpHome(tester);
    await tester.tap(find.text('Reels'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Two reels: after the last one the first comes again, and again.
    for (final (page, partner) in ['p1', 'p2', 'p1', 'p2', 'p1'].indexed) {
      expect(
        find.byKey(ValueKey('reel-call-$partner#0')).hitTestable(),
        findsOneWidget,
        reason: 'page $page',
      );
      await tester.drag(find.byType(PageView), const Offset(0, -600));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> doubleTap() async {
      final middle = tester.getCenter(find.byType(PageView));
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 400));
    }

    await doubleTap();
    expect(h.api.favoritePaths, ['/api/discover/p2/favorite']);
    expect(find.text('Favourited'), findsWidgets);
    // Again: stays a favourite.
    await doubleTap();
    expect(h.api.favoritePaths, hasLength(1));
    await tester.pump(const Duration(seconds: 5)); // the toast goes
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the banner of a brand new chat shows who wrote', (tester) async {
    final transport = _Transport();
    final h = await _pumpHome(tester, transport: transport);
    transport.server('connect');
    await tester.pump(const Duration(seconds: 1));

    h.api.newChats.add({
      'id': 'conv9',
      'other': {'id': 'p9', 'name': 'Meera', 'avatarUrl': '/m.jpg'},
      'lastMessage': 'Hi',
    });
    transport.server('message:new', {
      'conversationId': 'conv9',
      'message': {
        '_id': 'm9',
        'text': 'Loved our call!',
        'senderRole': 'partner',
        'createdAt': '2026-12-24T10:00:00.000Z',
      },
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final banner = find.byKey(const ValueKey('message-notification'));
    Finder inBanner(Finder f) => find.descendant(of: banner, matching: f);
    expect(inBanner(find.text('Meera')), findsOneWidget);
    expect(inBanner(find.text('Loved our call!')), findsOneWidget);
    expect(inBanner(find.text('New message')), findsNothing);
    expect(
      tester.widget<AvatarImage>(inBanner(find.byType(AvatarImage))).asset,
      contains('/m.jpg'),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets(
    'Reel Favourite remains intact and Reel Chat opens ChatDetailsScreen for the reel partner',
    (tester) async {
      final h = await _pumpHome(tester);

      // Switch to Reels tab.
      await tester.tap(find.text('Reels'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Favourite still hits /api/discover/p1/favorite unchanged.
      await tester.tap(find.byKey(const ValueKey('reel-favorite-p1#0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.api.favoritePaths, ['/api/discover/p1/favorite']);

      // Tap Chat on reel -> navigates to ChatDetailsScreen with p1's conversation.
      await tester.tap(find.byKey(const ValueKey('reel-chat-p1#0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Hello from reel chat'), findsOneWidget);
      expect(find.text('Aanya'), findsWidgets);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reel Video Call triggers existing eligibility + call flow for online partner and shows offline dialog for offline partner',
    (tester) async {
      final h = await _pumpHome(tester);

      await tester.tap(find.text('Reels'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Online reel partner -> triggers DiscoverVideoCallRequested -> check-eligibility + RealCallScreen.
      await tester.tap(find.byKey(const ValueKey('reel-call-p1#0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(h.api.eligibilityBodies, [
        {'partnerId': 'p1'},
      ]);
      expect(find.byType(RealCallScreen), findsOneWidget);

      // Clean up active call screen before testing offline partner.
      await tester.pumpWidget(const SizedBox());
      final h2 = await _pumpHome(tester);
      await tester.tap(find.text('Reels'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Swipe vertically to second reel (p2, offline in Discover).
      await tester.drag(find.byType(PageView), const Offset(0, -600));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('reel-call-p2#0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        find.byKey(const ValueKey('partner-offline-dialog')),
        findsOneWidget,
      );
      expect(h2.api.eligibilityBodies, isEmpty);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Tapping a fake chat notification banner navigates to the existing ChatDetailsScreen for that partner',
    (tester) async {
      await _pumpHome(tester, messageNotifications: true);

      // Fake message notification fires at 60 s.
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final banner = find.byKey(const ValueKey('message-notification'));
      expect(banner, findsOneWidget);

      // Tap banner -> hides banner and navigates to ChatDetailsScreen for the partner.
      await tester.tap(banner);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(banner, findsNothing);
      final isConv1 = find.text('Hello from reel chat').evaluate().isNotEmpty;
      final isConv2 =
          find.text('Hello from Bela notification').evaluate().isNotEmpty;
      expect(isConv1 || isConv2, isTrue);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
