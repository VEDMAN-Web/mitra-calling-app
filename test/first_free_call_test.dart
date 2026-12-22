import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:mitra_user_app/data/models/call_eligibility_response.dart';
import 'package:mitra_user_app/data/models/call_token.dart';
import 'package:mitra_user_app/data/models/guest_user_model.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/auth_repository.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/data/repositories/permission_repository.dart';
import 'package:mitra_user_app/data/repositories/profile_repository.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/data/repositories/safety_repository.dart';
import 'package:mitra_user_app/data/repositories/wallet_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_video_call_bloc.dart';
import 'package:mitra_user_app/features/home/home_actions.dart';
import 'package:mitra_user_app/features/home/view/home_screen.dart';
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_checkout.dart';

const _partner = ProfileModel(
  id: 'p1',
  name: 'Aanya',
  isReal: false,
  isOnline: true,
);

class _Api extends Fake implements ApiService {
  _Api({this.diamondBalance = 0, this.emailIsNewUser = true});

  int diamondBalance;
  bool emailIsNewUser;
  int eligibilityCalls = 0;
  final List<Object?> tokenBodies = [];
  final List<Object?> stopBodies = [];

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
              'bestValue': true,
            },
          ],
        },
      );
    }
    if (path == '/api/users/me') {
      return const ApiResponse(
        statusCode: 200,
        data: {'_id': 'u1', 'name': 'User 1', 'isGuest': false},
      );
    }
    return const ApiResponse(statusCode: 200, data: <String, dynamic>{});
  }

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    if (path == '/api/auth/guest') {
      return const ApiResponse(
        statusCode: 200,
        data: {
          'token': 'guest_jwt',
          'user': {
            '_id': '6b0e9809f4645b4a7d3ae161',
            'name': 'Guest',
            'isGuest': true,
          },
        },
      );
    }
    if (path == '/api/auth/email/otp/verify') {
      return ApiResponse(
        statusCode: 200,
        data: {
          'token': 'email_jwt',
          'isNewUser': emailIsNewUser,
          'user': {
            '_id': emailIsNewUser
                ? '6b0e9809f4645b4a7d3ae162'
                : '6b0e9809f4645b4a7d3ae163',
            'name': 'User',
            'isGuest': false,
            'freeCallAvailable': emailIsNewUser,
          },
        },
      );
    }
    if (path == '/api/calls/check-eligibility') {
      eligibilityCalls++;
      return ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': diamondBalance >= 50},
      );
    }
    if (path == '/api/calls/agora-token') {
      tokenBodies.add(data);
      return const ApiResponse(
        statusCode: 200,
        data: {
          'callId': 'call_free_1',
          'channel': 'chan_1',
          'token': 'agora_tok',
          'uid': 5,
          'publisherUid': 7,
        },
      );
    }
    if (path == '/api/calls/agora-publisher/stop') {
      stopBodies.add(data);
    }
    return const ApiResponse(statusCode: 200, data: {'success': true});
  }
}

class _Transport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  final List<(String, Object)> emits = [];
  final List<void Function(dynamic)> acks = [];
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      (handlers[event] ??= []).add(handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {
    emits.add((event, data));
    acks.add(ack);
  }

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

class _Engine implements RealCallEngine {
  final List<String> log = [];
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  void push(RealCallEngineEvent e) => _events.add(e);

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async => log.add('join');

  @override
  Future<void> leave() async => log.add('leave');

  @override
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  }) async => log.add('view');

  @override
  Future<void> leaveViewer() async => log.add('leaveViewer');

  @override
  Future<void> setRemoteAudioMuted(bool muted) async {}

  @override
  Future<void> setMuted(bool muted) async {}

  @override
  Future<void> switchCamera() async {}

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() async => _events.close();
}

class _GrantedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.granted;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.granted;
}

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('First free video call for newly registered users + duration limits', () {
    test(
      'new email registration gets 1st outgoing call FREE (no eligibility API, 30s limit); 2nd call uses eligibility API + 59s limit',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final tokens = TokenManager(prefs);
        final api = _Api(diamondBalance: 0, emailIsNewUser: true);
        final auth = AuthRepository(apiService: api, tokenManager: tokens);
        final freeCall = FreeCallRepository(prefs: prefs);
        final transport = _Transport();
        final socket = ChatSocketService(
          tokenManager: tokens,
          transportFactory: (_, _) => transport,
        );
        socket.connect();
        transport.server('connect');
        final engine = _Engine();
        final discover = DiscoverVideoCallBloc(
          repository: DiscoverRepository(apiService: api),
          freeCall: freeCall,
          userId: () => tokens.userId,
        );
        final real = RealCallBloc(
          repository: RealCallRepository(socket: socket, tokenManager: tokens),
          engine: engine,
          permissions: _GrantedPermissions(),
          freeCall: freeCall,
          realCallDuration: const Duration(milliseconds: 590),
          freeCallDuration: const Duration(milliseconds: 300),
        );
        addTearDown(() async {
          await real.close();
          await discover.close();
          socket.dispose();
          await engine.dispose();
        });

        await auth.verifyEmailOtp('new@example.com', '123456');
        expect(freeCall.hasAvailableFreeCall, isTrue);

        // First call: skips check-eligibility completely and sets isFreeCall=true.
        discover.add(const DiscoverVideoCallRequested(_partner));
        await _settle();
        expect(api.eligibilityCalls, 0);
        expect(discover.state.isFreeCall, isTrue);
        expect(discover.state.accessNotice, 0);

        // Rejecting/cancelling BEFORE connecting must NOT consume free call.
        real.add(RealCallRequested(_partner, isFreeCall: discover.state.isFreeCall));
        await _settle();
        expect(transport.emits.last.$1, 'call:start');
        transport.acks.last({
          'call': {'_id': 'c_cancel'},
          'channel': 'c_cancel',
          'token': 'tok',
        });
        await _settle();
        real.add(const RealCallEndPressed());
        await _settle();
        transport.acks.last({'call': {}});
        await _settle();
        discover.add(const DiscoverRealCallFinished(wasActive: false));
        await _settle();
        expect(freeCall.hasAvailableFreeCall, isTrue);

        // First actual connected call: connects via RealCallJoined -> consumes free call,
        // ignores diamonds deducted, and auto-ends at freeCallDuration (30s).
        discover.add(const DiscoverVideoCallRequested(_partner));
        await _settle();
        expect(api.eligibilityCalls, 0);
        real.add(RealCallRequested(_partner, isFreeCall: discover.state.isFreeCall));
        await _settle();
        transport.acks.last({
          'call': {'_id': 'c_free'},
          'channel': 'c_free',
          'token': 'tok',
        });
        await _settle();
        transport.server('call:accepted', {'callId': 'c_free', 'channel': 'c_free'});
        await _settle();
        engine.push(const RealCallJoined());
        await _settle();
        transport.acks.last(<String, dynamic>{}); // call:joined ack

        expect(freeCall.hasAvailableFreeCall, isFalse);
        expect(freeCall.isFreeCallUsed, isTrue);
        transport.server('call:diamonds_deducted', {
          'callId': 'c_free',
          'diamondBalance': 0,
        });
        await _settle();
        expect(real.state.diamondBalance, isNull);

        // Still active before 300ms (29s scaled), ends at 300ms (30s scaled).
        await Future<void>.delayed(const Duration(milliseconds: 220));
        expect(real.state.status, RealCallStatus.active);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        await _settle();
        expect(transport.emits.last.$1, 'call:end');
        transport.acks.last({'call': {}});
        await _settle();
        expect(real.state.status, RealCallStatus.idle);
        discover.add(const DiscoverRealCallFinished(wasActive: true));
        await _settle();
        expect(api.eligibilityCalls, 1);
        expect(discover.state.continuePrompt, _partner);
        discover.add(const DiscoverVideoCallContinueDismissed());
        await _settle();

        // Second call: MUST call check-eligibility and block with 0 diamonds.
        discover.add(const DiscoverVideoCallRequested(_partner));
        await _settle();
        expect(api.eligibilityCalls, 2);
        expect(discover.state.realCall, isNull);
        expect(discover.state.accessNotice, 1);
      },
    );

    test('returning user (isNewUser=false) does NOT get a free call', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      final api = _Api(diamondBalance: 0, emailIsNewUser: false);
      final auth = AuthRepository(apiService: api, tokenManager: tokens);
      final freeCall = FreeCallRepository(prefs: prefs);
      final discover = DiscoverVideoCallBloc(
        repository: DiscoverRepository(apiService: api),
        freeCall: freeCall,
      );
      addTearDown(discover.close);

      await auth.verifyEmailOtp('old@example.com', '123456');
      expect(freeCall.hasAvailableFreeCall, isFalse);

      discover.add(const DiscoverVideoCallRequested(_partner));
      await _settle();
      expect(api.eligibilityCalls, 1);
      expect(discover.state.accessNotice, 1);
    });

    test('RealCallBloc default realCallDuration is strictly 59s and freeCallDuration is 30s', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: false);
      final transport = _Transport();
      final socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      final engine = _Engine();
      final real = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
      );
      expect(real.realCallDuration, const Duration(seconds: 59));
      expect(real.freeCallDuration, const Duration(seconds: 30));
      await real.close();
      socket.dispose();
      await engine.dispose();
    });

    test('incoming real call (call:incoming) for newly registered user gets 30s free call once', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      final api = _Api(diamondBalance: 0, emailIsNewUser: true);
      final auth = AuthRepository(apiService: api, tokenManager: tokens);
      await auth.verifyEmailOtp('new@example.com', '123456');

      final freeCall = FreeCallRepository(prefs: prefs);
      expect(freeCall.hasAvailableFreeCall, isTrue);

      final transport = _Transport();
      final socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      socket.connect();
      transport.server('connect');
      final engine = _Engine();
      final real = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
        freeCall: freeCall,
        realCallDuration: const Duration(milliseconds: 590),
        freeCallDuration: const Duration(milliseconds: 300),
      );
      addTearDown(() async {
        await real.close();
        socket.dispose();
        await engine.dispose();
      });

      transport.server('call:incoming', {
        'callId': 'inc_1',
        'channel': 'inc_1',
        'caller': {'_id': 'p1', 'name': 'Aanya'},
      });
      await _settle();
      real.add(const RealCallAcceptPressed());
      await _settle();
      transport.acks.last({'token': 'inc_tok'});
      await _settle();
      engine.push(const RealCallJoined());
      await _settle();
      transport.acks.last(<String, dynamic>{});

      expect(real.state.isFreeCall, isTrue);
      expect(freeCall.hasAvailableFreeCall, isFalse);

      // Must end at 300ms (30s scaled), NOT stay open until 590ms (59s scaled).
      await Future<void>.delayed(const Duration(milliseconds: 340));
      await _settle();
      expect(transport.emits.last.$1, 'call:end');
      transport.acks.last({'call': {}});
      await _settle();
      expect(real.state.status, RealCallStatus.idle);
    });

    testWidgets(
      'newly registered user accepts first incoming recorded call with 0 diamonds: FREE, no eligibility call, 30s limit; 2nd call asks diamonds',
      (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(1230, 2520);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({
          'permission_flow_completed': true,
        });
        final prefs = await SharedPreferences.getInstance();
        final tokens = TokenManager(prefs);
        final api = _Api(diamondBalance: 0);
        final auth = AuthRepository(apiService: api, tokenManager: tokens);
        await auth.verifyEmailOtp('new@example.com', '123456');

        final socket = ChatSocketService(
          tokenManager: tokens,
          transportFactory: (_, _) => _Transport(),
        );
        addTearDown(socket.dispose);
        final engine = _Engine();
        addTearDown(engine.dispose);
        final freeCall = FreeCallRepository(prefs: prefs);

        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider.value(value: tokens),
              RepositoryProvider<ApiService>.value(value: api),
              RepositoryProvider.value(value: socket),
              RepositoryProvider(
                create: (_) => PermissionRepository(
                  service: _GrantedPermissions(),
                  prefs: prefs,
                ),
              ),
              RepositoryProvider(
                create: (_) => DiscoverRepository(apiService: api, socket: socket),
              ),
              RepositoryProvider.value(value: freeCall),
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
              RepositoryProvider<PaymentCheckout>.value(value: FakeCheckout()),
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

        // 1st incoming recorded call at 7s -> accept with 0 diamonds -> opens video call FREE!
        await tester.pump(const Duration(seconds: 7));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const ValueKey('incoming-recorded-call-screen')), findsOneWidget);

        final accept = find.descendant(
          of: find.byKey(const ValueKey('recorded-call-accept')),
          matching: find.byType(InkWell),
        );
        await tester.tap(accept);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byKey(const ValueKey('call-limit-dialog')), findsNothing);
        expect(find.byKey(const ValueKey('video-call')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('video-call-free-trial-pill')),
          findsOneWidget,
        );
        expect(api.eligibilityCalls, 0);
        expect(api.tokenBodies, hasLength(1));

        // Publisher joins -> free call consumed.
        engine.push(const RealCallJoined());
        engine.push(const RealCallRemoteJoined(7));
        await tester.pump();
        expect(freeCall.hasAvailableFreeCall, isFalse);

        // Stays open at 29s, ends strictly at 30s!
        await tester.pump(const Duration(seconds: 29));
        expect(find.byKey(const ValueKey('video-call')), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('video-call')), findsNothing);
        await tester.pump(const Duration(seconds: 4)); // flush snackbar timers
        expect(api.stopBodies, [
          {'callId': 'call_free_1'},
        ]);

        // 2nd incoming recorded call (15s after call end) -> MUST open Buy Diamonds dialog!
        await tester.pump(const Duration(seconds: 15));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const ValueKey('incoming-recorded-call-screen')), findsOneWidget);
        await tester.tap(accept);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const ValueKey('call-limit-dialog')), findsOneWidget);
        expect(find.byKey(const ValueKey('video-call')), findsNothing);

        await tester.pumpWidget(const SizedBox());
      },
    );

    test(
      'quickLogin new device gets 1 free call even if /users/me returns guest or omits freeCallAvailable; models parse backend fields',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final tokens = TokenManager(prefs);
        final api = _Api(diamondBalance: 0, emailIsNewUser: false);
        final auth = AuthRepository(apiService: api, tokenManager: tokens);
        final freeCall = FreeCallRepository(prefs: prefs);

        await auth.quickLogin();
        expect(freeCall.hasAvailableFreeCall, isTrue);

        // Server sync must not wipe an unused new-device free call or reset
        // consumption after logout/re-register on the same device.
        await freeCall.syncWithServer(
          freeCallAvailable: false,
          userId: tokens.userId,
          isGuest: true,
        );
        expect(freeCall.hasAvailableFreeCall, isTrue);

        await freeCall.markFreeCallUsed(userId: tokens.userId);
        expect(freeCall.hasAvailableFreeCall, isFalse);

        // Re-registering or server claiming freeCallAvailable=true cannot
        // unlock a second free call on the same device.
        await auth.verifyEmailOtp('second@example.com', '123456');
        await freeCall.syncWithServer(
          freeCallAvailable: true,
          userId: 'other_user',
          isGuest: false,
        );
        expect(freeCall.hasAvailableFreeCall, isFalse);

        final user = GuestUserModel.fromJson({
          '_id': 'u_new',
          'isGuest': false,
          'diamondBalance': 0,
          'freeCallAvailable': true,
        });
        expect(user.freeCallAvailable, isTrue);
        expect(user.toJson()['freeCallAvailable'], isTrue);

        final eligibility = CallEligibilityResponse.fromJson({
          'hasEnoughDiamonds': true,
          'freeCallAvailable': true,
          'freeCallSeconds': 30,
        });
        expect(eligibility.hasEnoughDiamonds, isTrue);
        expect(eligibility.freeCallAvailable, isTrue);
        expect(eligibility.freeCallSeconds, 30);

        final token = CallToken.fromJson({
          'channel': 'ch1',
          'token': 'tok1',
          'isFreeTrial': true,
          'freeCallSeconds': 30,
        });
        expect(token.isFreeTrial, isTrue);
        expect(token.freeCallSeconds, 30);
      },
    );

    testWidgets(
      'quickLogin new user + 0 diamonds + incoming recorded call Accept connects FREE after /users/me loads (no Purchase Diamonds); rejecting 1st keeps eligibility',
      (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(1230, 2520);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({
          'permission_flow_completed': true,
        });
        final prefs = await SharedPreferences.getInstance();
        final tokens = TokenManager(prefs);
        final api = _Api(diamondBalance: 0);
        final auth = AuthRepository(apiService: api, tokenManager: tokens);
        await auth.quickLogin();

        final socket = ChatSocketService(
          tokenManager: tokens,
          transportFactory: (_, _) => _Transport(),
        );
        addTearDown(socket.dispose);
        final engine = _Engine();
        addTearDown(engine.dispose);
        final freeCall = FreeCallRepository(prefs: prefs);

        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider.value(value: tokens),
              RepositoryProvider<ApiService>.value(value: api),
              RepositoryProvider.value(value: socket),
              RepositoryProvider(
                create: (_) => PermissionRepository(
                  service: _GrantedPermissions(),
                  prefs: prefs,
                ),
              ),
              RepositoryProvider(
                create: (_) => DiscoverRepository(apiService: api, socket: socket),
              ),
              RepositoryProvider.value(value: freeCall),
              RepositoryProvider.value(
                value: const StartupPopups(
                  showPurchaseDialog: false,
                  messageNotifications: false,
                  recordedCalls: true,
                ),
              ),
              RepositoryProvider(create: (_) => HomeActions()),
              RepositoryProvider(
                create: (_) => RealCallRepository(
                  socket: socket,
                  tokenManager: tokens,
                ),
              ),
              RepositoryProvider<RealCallEngine>.value(value: engine),
              RepositoryProvider(
                create: (_) => ChatRepository(apiService: api, socket: socket),
              ),
              RepositoryProvider(
                create: (_) => ProfileRepository(apiService: api),
              ),
              RepositoryProvider(
                create: (_) => DiamondRepository(apiService: api),
              ),
              RepositoryProvider<PaymentCheckout>.value(value: FakeCheckout()),
              RepositoryProvider(
                create: (_) => SafetyRepository(apiService: api),
              ),
              RepositoryProvider(
                create: (_) => WalletRepository(apiService: api),
              ),
            ],
            child: BlocProvider(
              create: (ctx) =>
                  WalletBloc(repository: ctx.read<WalletRepository>()),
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

        // ProfileLoaded (/api/users/me) already finished above; eligibility MUST remain true.
        expect(freeCall.hasAvailableFreeCall, isTrue);

        // 1st incoming call at 7s -> Decline -> eligibility MUST still be true!
        await tester.pump(const Duration(seconds: 7));
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.byKey(const ValueKey('incoming-recorded-call-screen')),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('recorded-call-decline')),
            matching: find.byType(InkWell),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(freeCall.hasAvailableFreeCall, isTrue);
        expect(find.byKey(const ValueKey('call-limit-dialog')), findsNothing);

        // 2nd incoming ring (15s later) -> Accept -> still connects FREE for 30s!
        await tester.pump(const Duration(seconds: 15));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('recorded-call-accept')),
            matching: find.byType(InkWell),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byKey(const ValueKey('call-limit-dialog')), findsNothing);
        expect(find.byKey(const ValueKey('video-call')), findsOneWidget);
        expect(api.eligibilityCalls, 0);

        engine.push(const RealCallJoined());
        engine.push(const RealCallRemoteJoined(7));
        await tester.pump();
        expect(freeCall.hasAvailableFreeCall, isFalse);

        // Ends strictly at 30s.
        await tester.pump(const Duration(seconds: 30));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('video-call')), findsNothing);
        await tester.pump(const Duration(seconds: 4));

        // 3rd ring (20s later) -> Accept -> MUST show Purchase Diamonds dialog!
        await tester.pump(const Duration(seconds: 20));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('recorded-call-accept')),
            matching: find.byType(InkWell),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const ValueKey('call-limit-dialog')), findsOneWidget);
        expect(find.byKey(const ValueKey('video-call')), findsNothing);

        await tester.pumpWidget(const SizedBox());
      },
    );

    test(
      'RealCallBloc handles call:incoming freeCallSeconds, call:free_trial_started, and out_of_diamonds end prompt',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final tokens = TokenManager(prefs);
        await tokens.saveSession(
          token: 'jwt',
          userId: 'a1b2c3d4',
          isGuest: false,
        );
        final transport = _Transport();
        final socket = ChatSocketService(
          tokenManager: tokens,
          transportFactory: (_, _) => transport,
        );
        socket.connect();
        transport.server('connect');
        final engine = _Engine();
        final freeCall = FreeCallRepository(prefs: prefs);
        final real = RealCallBloc(
          repository: RealCallRepository(socket: socket, tokenManager: tokens),
          engine: engine,
          permissions: _GrantedPermissions(),
          freeCall: freeCall,
        );
        addTearDown(() async {
          await real.close();
          socket.dispose();
          await engine.dispose();
        });

        transport.server('call:incoming', {
          'callId': 'inc_free',
          'channel': 'inc_free',
          'freeCallSeconds': 30,
          'caller': {'_id': 'p1', 'name': 'Aanya'},
        });
        await _settle();
        expect(real.state.isFreeCall, isTrue);
        expect(real.state.freeCallSeconds, 30);

        real.add(const RealCallAcceptPressed());
        await _settle();
        transport.acks.last({'token': 'inc_tok'});
        await _settle();
        engine.push(const RealCallJoined());
        await _settle();
        transport.acks.last(<String, dynamic>{});

        transport.server('call:free_trial_started', {
          'callId': 'inc_free',
          'freeCallSeconds': 30,
        });
        await _settle();
        expect(real.state.freeTrialStartedNotice, 1);
        expect(freeCall.hasAvailableFreeCall, isFalse);

        transport.server('call:ended', {
          'callId': 'inc_free',
          'durationSeconds': 30,
          'reason': 'out_of_diamonds',
        });
        await _settle();
        expect(real.state.status, RealCallStatus.idle);
        expect(real.state.lastEndReason, 'out_of_diamonds');
        expect(real.state.lastEndWasFreeTrial, isTrue);
        expect(real.state.endMessage, contains('30s trial ended'));
      },
    );
  });
}
