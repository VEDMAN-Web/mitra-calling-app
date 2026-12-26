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
import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/core/router/app_router.dart';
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
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';
import 'support/fake_checkout.dart';

class _Api extends Fake implements ApiService {
  _Api({required this.diamondBalance});

  int diamondBalance;
  static const int _minimumDiamonds = 50;
  final List<Object?> tokenBodies = [];
  final List<Object?> orderBodies = [];
  final List<Object?> verifyBodies = [];
  int eligibilityCalls = 0;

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
              'isReal': false,
            },
          ],
          'hasMore': false,
        },
      );
    }
    if (path == '/api/chats') {
      return const ApiResponse(statusCode: 200, data: {'conversations': []});
    }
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
              '_id': 'pk_100',
              'diamonds': 100,
              'price': 99,
              'originalPrice': 199,
              'discountPercent': 50,
              'bestValue': true,
            },
          ],
        },
      );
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
    if (path == '/api/calls/check-eligibility') {
      eligibilityCalls++;
      return ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': diamondBalance >= _minimumDiamonds},
      );
    }
    if (path == '/api/calls/agora-token') {
      tokenBodies.add(data);
      return const ApiResponse(
        statusCode: 200,
        data: {
          'callId': 'call_1',
          'channel': 'chan_1',
          'token': 'viewer_token',
          'uid': 5,
          'publisherUid': 7,
        },
      );
    }
    if (path == '/api/diamonds/razorpay/order') {
      orderBodies.add(data);
      return const ApiResponse(
        statusCode: 201,
        data: {
          'keyId': 'rzp_test_key',
          'orderId': 'order_pk_100',
          'amount': 9900,
          'currency': 'INR',
        },
      );
    }
    if (path == '/api/diamonds/razorpay/verify') {
      verifyBodies.add(data);
      diamondBalance += 100;
      return ApiResponse(
        statusCode: 200,
        data: {
          'message': 'Purchase successful',
          'diamondBalance': diamondBalance,
        },
      );
    }
    return const ApiResponse(statusCode: 200, data: {'success': true});
  }
}

class _CallEngine implements RealCallEngine {
  final List<String> joins = [];
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  void push(RealCallEngineEvent e) => _events.add(e);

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
  }) async {
    joins.add('view:$channel:$uid');
    _events.add(const RealCallJoined());
    _events.add(const RealCallRemoteJoined(7));
  }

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

Future<({ _Api api, _CallEngine engine, FakeCheckout checkout })> _pumpHome(
  WidgetTester tester, {
  required int initialDiamonds,
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1230, 2520);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'permission_flow_completed': true});
  final prefs = await SharedPreferences.getInstance();
  final tokens = TokenManager(prefs);
  await tokens.saveSession(
    token: 'jwt',
    userId: '6b0e9809f4645b4a7d3ae166',
    isGuest: true,
  );
  final api = _Api(diamondBalance: initialDiamonds);
  final engine = _CallEngine();
  final checkout = FakeCheckout();
  final socket = ChatSocketService(tokenManager: tokens);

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
        RepositoryProvider(create: (_) => FreeCallRepository(prefs: prefs)),
        RepositoryProvider.value(
          value: const StartupPopups(
            showPurchaseDialog: false,
            messageNotifications: false,
            recordedCalls: true,
          ),
        ),
        RepositoryProvider(create: (_) => HomeActions()),
        RepositoryProvider(
          create: (_) => RealCallRepository(socket: socket, tokenManager: tokens),
        ),
        RepositoryProvider<RealCallEngine>.value(value: engine),
        RepositoryProvider(
          create: (_) => ChatRepository(apiService: api, socket: socket),
        ),
        RepositoryProvider(create: (_) => ProfileRepository(apiService: api)),
        RepositoryProvider(create: (_) => DiamondRepository(apiService: api)),
        RepositoryProvider<PaymentCheckout>.value(value: checkout),
        RepositoryProvider(create: (_) => SafetyRepository(apiService: api)),
        RepositoryProvider(create: (_) => WalletRepository(apiService: api)),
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
  return (api: api, engine: engine, checkout: checkout);
}

void main() {
  final incoming = find.byKey(const ValueKey('incoming-recorded-call-screen'));
  final accept = find.descendant(
    of: find.byKey(const ValueKey('recorded-call-accept')),
    matching: find.byType(InkWell),
  );
  final purchaseDialog = find.byKey(const ValueKey('call-limit-dialog'));
  final videoCall = find.byKey(const ValueKey('video-call'));

  testWidgets(
    'User with sufficient diamonds accepts incoming call and connects normally',
    (tester) async {
      final h = await _pumpHome(tester, initialDiamonds: 120);

      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 400));
      expect(incoming, findsOneWidget);

      await tester.tap(accept);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(purchaseDialog, findsNothing);
      expect(videoCall, findsOneWidget);
      expect(h.api.tokenBodies, hasLength(1));
      expect(h.engine.joins, ['view:chan_1:5']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'User with zero diamonds sees Purchase Diamonds dialog, buys pack, and proceeds with single call session',
    (tester) async {
      final h = await _pumpHome(tester, initialDiamonds: 0);

      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 400));
      expect(incoming, findsOneWidget);

      await tester.tap(accept);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Call has NOT started; Purchase Diamonds dialog is shown instead.
      expect(videoCall, findsNothing);
      expect(h.api.tokenBodies, isEmpty);
      expect(h.engine.joins, isEmpty);
      expect(purchaseDialog, findsOneWidget);

      // Buy diamonds inside the existing dialog.
      await tester.tap(find.byKey(const ValueKey('call-limit-continue')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      // Purchase succeeded once; call proceeds once with no duplicates.
      expect(h.checkout.opened, hasLength(1));
      expect(h.api.orderBodies, hasLength(1));
      expect(h.api.verifyBodies, hasLength(1));
      expect(purchaseDialog, findsNothing);
      expect(videoCall, findsOneWidget);
      expect(h.api.tokenBodies, hasLength(1));
      expect(h.engine.joins, ['view:chan_1:5']);

      await tester.pump(const Duration(seconds: 4)); // flush AppToast timer
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'User with insufficient diamonds sees Purchase Diamonds dialog; closing without buying does not start call',
    (tester) async {
      final h = await _pumpHome(tester, initialDiamonds: 10);

      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 400));
      expect(incoming, findsOneWidget);

      await tester.tap(accept);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(h.api.eligibilityCalls, 1);
      expect(videoCall, findsNothing);
      expect(h.api.tokenBodies, isEmpty);
      expect(purchaseDialog, findsOneWidget);

      // Close without buying -> call does NOT start.
      await tester.tap(find.byKey(const ValueKey('call-limit-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(purchaseDialog, findsNothing);
      expect(videoCall, findsNothing);
      expect(h.api.tokenBodies, isEmpty);
      expect(h.engine.joins, isEmpty);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
