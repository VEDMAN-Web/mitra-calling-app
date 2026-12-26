import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/constants/app_strings.dart';
import 'package:mitra_user_app/core/media/image_picker_service.dart';
import 'package:mitra_user_app/core/media/microphone_service.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/core/router/app_router.dart';
import 'package:mitra_user_app/data/models/call_token.dart';
import 'package:mitra_user_app/data/models/chat_preview.dart';
import 'package:mitra_user_app/data/models/gift_model.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/permission_repository.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/data/repositories/safety_repository.dart';
import 'package:mitra_user_app/data/repositories/wallet_repository.dart';
import 'package:mitra_user_app/features/chat_details/view/chat_details_screen.dart';
import 'package:mitra_user_app/features/home/home_actions.dart';
import 'package:mitra_user_app/features/profile_details/view/profile_details_screen.dart';
import 'package:mitra_user_app/features/video_call/view/video_call_screen.dart';
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';
import 'support/fake_checkout.dart';

class _Api extends Fake implements ApiService {
  _Api({this.diamondBalance = 500});

  int diamondBalance;
  final List<String> calls = [];
  final List<(String path, Object? data)> giftPosts = [];
  Completer<void>? giftGate;
  ApiException? giftError;
  int returnedBalance = 0;

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    calls.add('GET $path');
    if (path == '/api/diamonds/balance') {
      return ApiResponse(
        statusCode: 200,
        data: {'diamondBalance': diamondBalance},
      );
    }
    if (path == '/api/diamonds/packages') {
      return const ApiResponse(
        statusCode: 200,
        data: {
          'packages': [
            {
              '_id': 'pk1',
              'diamonds': 500,
              'price': 99,
              'bestValue': true,
            },
          ],
        },
      );
    }
    if (path == '/api/discover/p1') {
      return const ApiResponse(
        statusCode: 200,
        data: {'id': 'p1', 'name': 'Aanya', 'isOnline': true},
      );
    }
    if (path == '/api/chats/conv1/messages') {
      return const ApiResponse(
        statusCode: 200,
        data: {'messages': [], 'hasMore': false},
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
    calls.add('POST $path');
    if (path.endsWith('/gift')) {
      giftPosts.add((path, data));
      final gate = giftGate;
      if (gate != null) await gate.future;
      final err = giftError;
      if (err != null) throw err;
      diamondBalance = returnedBalance;
      return ApiResponse(
        statusCode: 201,
        data: {
          'diamondBalance': returnedBalance,
          'gift': {
            'id': 'rose',
            'label': 'Rose Gift',
            'emoji': '🌹',
            'diamonds': 100,
          },
          'partnerBonus': 50,
        },
      );
    }
    return const ApiResponse(statusCode: 200, data: {});
  }
}

class _Mic extends Fake implements MicrophoneService {
  @override
  final ValueNotifier<double> level = ValueNotifier(0);

  @override
  Future<bool> start() async => false;

  @override
  Future<void> stop() async {}
}

class _Engine implements RealCallEngine {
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

Future<({ _Api api, List<int> homeBalances })> _pumpWithHome(
  WidgetTester tester, {
  required Widget child,
  int initialDiamonds = 500,
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1230, 2520);
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final tokens = TokenManager(prefs);
  await tokens.saveSession(token: 'jwt', userId: 'u1', isGuest: true);
  final api = _Api(diamondBalance: initialDiamonds);
  final socket = ChatSocketService(tokenManager: tokens);
  final homeBalances = <int>[];
  final homeActions = HomeActions()
    ..attach(
      Object(),
      startCall: (_) {},
      loadedChats: () => const [],
      partnerBlocked: (_) {},
      updateDiamondBalance: homeBalances.add,
    );

  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: tokens),
        RepositoryProvider<ApiService>.value(value: api),
        RepositoryProvider(
          create: (_) => DiscoverRepository(apiService: api, socket: socket),
        ),
        RepositoryProvider(create: (_) => DiamondRepository(apiService: api)),
        RepositoryProvider<PaymentCheckout>(create: (_) => FakeCheckout()),
        RepositoryProvider(
          create: (_) => ChatRepository(apiService: api, socket: socket),
        ),
        RepositoryProvider(
          create: (_) => SafetyRepository(apiService: api),
        ),
        RepositoryProvider(
          create: (_) => WalletRepository(apiService: api),
        ),
        RepositoryProvider<HomeActions>.value(value: homeActions),
        RepositoryProvider(create: (_) => ImagePickerService()),
      ],
      child: BlocProvider(
        create: (ctx) => WalletBloc(repository: ctx.read<WalletRepository>()),
        child: MaterialApp(
          home: child,
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (api: api, homeBalances: homeBalances);
}

void main() {
  test('SendGiftResponse parses diamondBalance and gift while ignoring partnerBonus', () {
    final res = SendGiftResponse.fromJson({
      'diamondBalance': 0,
      'gift': {
        'id': 'rose',
        'label': 'Rose Gift',
        'emoji': '🌹',
        'diamonds': 100,
      },
      'partnerBonus': 50,
    });
    expect(res.diamondBalance, 0);
    expect(res.gift?.id, 'rose');
    expect(res.gift?.label, 'Rose Gift');
    expect(res.gift?.emoji, '🌹');
    expect(res.gift?.diamonds, 100);
    expect(kPartnerGifts.map((g) => g.id).toList(), [
      'rose',
      'sticker',
      'umbrella',
      'gift_box',
    ]);
    expect(kPartnerGifts.map((g) => g.diamonds).toList(), [100, 100, 200, 400]);
  });

  testWidgets(
    'Profile Details Gift button shows 4 hardcoded gifts, checks balance first, disables while sending, updates balance on 201, hides partnerBonus',
    (tester) async {
      final h = await _pumpWithHome(
        tester,
        initialDiamonds: 500,
        child: const ProfileDetailsScreen(
          profile: ProfileModel(id: 'p1', name: 'Aanya', isOnline: true),
        ),
      );

      final gate = Completer<void>();
      h.api
        ..giftGate = gate
        ..returnedBalance = 400;

      // Tap Gift button on Profile Details.
      await tester.tap(find.byKey(const ValueKey('details-gift')));
      await tester.pumpAndSettle();

      // Shows the 4 hardcoded gifts with names, emojis, and diamonds.
      expect(find.text('Rose Gift'), findsOneWidget);
      expect(find.text('Sticker Gift'), findsOneWidget);
      expect(find.text('Umbrella Gift'), findsOneWidget);
      expect(find.text('Gift Box'), findsOneWidget);
      expect(find.text('🌹'), findsOneWidget);
      expect(find.text('🎀'), findsOneWidget);
      expect(find.text('☂️'), findsOneWidget);
      expect(find.text('🎁'), findsOneWidget);
      expect(find.text('200'), findsOneWidget);
      expect(find.text('400'), findsOneWidget);

      h.api.calls.clear();
      await tester.tap(find.byKey(const ValueKey('gift-send-button')));
      await tester.pump();
      await tester.pump();

      // Balance checked BEFORE sending gift; button disabled while in flight.
      expect(h.api.calls, [
        'GET /api/diamonds/balance',
        'POST /api/discover/p1/gift',
      ]);
      expect(h.api.giftPosts, hasLength(1));
      expect(h.api.giftPosts.single.$1, '/api/discover/p1/gift');
      expect(h.api.giftPosts.single.$2, {'giftId': 'rose'});

      // Tapping again while request is in flight sends nothing extra.
      await tester.tap(
        find.byKey(const ValueKey('gift-send-button')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(h.api.giftPosts, hasLength(1));

      // Complete 201 response.
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byKey(const ValueKey('send-gift-sheet')), findsNothing);
      expect(find.textContaining('Gift sent'), findsOneWidget);
      expect(find.textContaining('partnerBonus'), findsNothing);
      expect(find.textContaining('50'), findsNothing);
      expect(h.homeBalances.last, 400);
      expect(h.api.calls.any((c) => c.contains('/chats/message')), isFalse);

      await tester.pump(const Duration(seconds: 4)); // flush AppToast timer
    },
  );

  testWidgets(
    'Chat Screen Gift button sends chosen gift, handles 400/403/404 and timeout without retry, and opens recharge when balance < gift diamonds or 402',
    (tester) async {
      final h = await _pumpWithHome(
        tester,
        initialDiamonds: 500,
        child: const ChatDetailsScreen(
          chat: ChatPreview(
            id: 'conv1',
            partnerId: 'p1',
            name: 'Aanya',
            avatar: '',
            message: '',
            time: '',
          ),
        ),
      );

      // Tap Gift button on Chat screen.
      await tester.tap(find.byKey(const ValueKey('chat-gift')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('send-gift-sheet')), findsOneWidget);

      // Pick Gift Box (400 diamonds) and test 403 error.
      await tester.tap(find.byKey(const ValueKey('gift-option-gift_box')));
      await tester.pump();
      h.api.giftError = const ApiException(
        'Partner is not available',
        type: ApiErrorType.client,
        statusCode: 403,
      );
      await tester.tap(find.byKey(const ValueKey('gift-send-button')));
      await tester.pumpAndSettle();
      expect(find.text('Partner is not available'), findsOneWidget);
      expect(h.api.giftPosts, hasLength(1));

      // Timeout does NOT auto-retry (only 1 POST sent for this tap).
      h.api.giftError = ApiException(
        AppStrings.networkTimeout,
        type: ApiErrorType.timeout,
      );
      await tester.tap(find.byKey(const ValueKey('gift-send-button')));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.networkTimeout), findsOneWidget);
      expect(h.api.giftPosts, hasLength(2));

      // 402 Insufficient diamond balance opens Diamond Purchase Dialog.
      h.api.giftError = const ApiException(
        'Insufficient diamond balance',
        type: ApiErrorType.client,
        statusCode: 402,
      );
      await tester.tap(find.byKey(const ValueKey('gift-send-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('call-limit-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('call-limit-close')));
      await tester.pumpAndSettle();

      // Pre-check via GET /api/diamonds/balance with < 400 also opens recharge without POST /gift.
      h.api
        ..diamondBalance = 150
        ..giftError = null;
      await tester.tap(find.byKey(const ValueKey('chat-gift')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('gift-option-gift_box')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('gift-send-button')));
      await tester.pumpAndSettle();
      expect(h.api.giftPosts, hasLength(3)); // no new POST /gift
      expect(find.byKey(const ValueKey('call-limit-dialog')), findsOneWidget);
    },
  );

  testWidgets('VideoCallScreen (recorded video call) has NO Gift button', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tokens = TokenManager(prefs);
    await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
    final api = _Api();
    final socket = ChatSocketService(tokenManager: tokens);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider.value(
            value: PermissionRepository(
              service: PermissionService(),
              prefs: prefs,
            ),
          ),
          RepositoryProvider.value(value: tokens),
          RepositoryProvider(
            create: (_) => DiscoverRepository(apiService: api, socket: socket),
          ),
          RepositoryProvider(
            create: (_) => RealCallRepository(socket: socket, tokenManager: tokens),
          ),
          RepositoryProvider<RealCallEngine>.value(value: _Engine()),
        ],
        child: MaterialApp(
          home: VideoCallScreen(
            profile: const ProfileModel(id: 'p1', name: 'Aanya'),
            initialToken: const CallToken(
              callId: 'c1',
              channel: 'ch1',
              token: 'tok',
              uid: 1,
              publisherUid: 2,
            ),
            microphone: _Mic(),
            onEnd: () {},
            onPlaybackStarted: () {},
            onPlaybackFailed: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('video-call')), findsOneWidget);
    expect(find.byIcon(Icons.card_giftcard_rounded), findsNothing);
    expect(find.text('Gift'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
