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
import 'package:mitra_user_app/data/models/profile_model.dart';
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
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:mitra_user_app/features/recorded_call/view/incoming_recorded_call_screen.dart';
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_checkout.dart';

class _Api extends Fake implements ApiService {
  final List<(String, Object?)> posts = [];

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
      return const ApiResponse(statusCode: 200, data: {'diamondBalance': 100});
    }
    if (path == '/api/diamonds/packages') {
      return const ApiResponse(statusCode: 200, data: {'packages': []});
    }
    if (path == '/api/users/me') {
      return const ApiResponse(
        statusCode: 200,
        data: {'_id': 'u1', 'name': 'User', 'isGuest': false},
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
    posts.add((path, data));
    return const ApiResponse(statusCode: 201, data: {'call': {'_id': 'c1'}});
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
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async {}

  @override
  Future<void> leave() async {}

  @override
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  }) async {}

  @override
  Future<void> leaveViewer() async {}

  @override
  Future<void> setMuted(bool muted) async {}

  @override
  Future<void> setRemoteAudioMuted(bool muted) async {}

  @override
  Future<void> switchCamera() async {}
  @override
  Future<void> setVideoEnabled(bool enabled) async {}

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() => _events.close();
}

class _GrantedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.granted;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.granted;
}

Future<({ _Api api })> _pumpHome(WidgetTester tester) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1230, 2520);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'permission_flow_completed': true});
  final prefs = await SharedPreferences.getInstance();
  final tokens = TokenManager(prefs);
  await tokens.saveSession(
    token: 'jwt',
    userId: '6b0e9809f4645b4a7d3ae166',
    isGuest: false,
  );
  final api = _Api();
  final engine = _Engine();
  addTearDown(engine.dispose);
  final socket = ChatSocketService(tokenManager: tokens);
  addTearDown(socket.dispose);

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
  return (api: api);
}

void main() {
  test('DiscoverRepository.recordCallOutcome sends /api/calls/outcome payload', () async {
    final api = _Api();
    final repo = DiscoverRepository(apiService: api);

    await repo.recordCallOutcome(
      partnerId: 'p1',
      status: CallOutcomeStatus.declined,
      initiatedBy: CallerRole.partner,
    );
    await repo.recordCallOutcome(
      partnerId: 'p2',
      status: CallOutcomeStatus.missed,
      initiatedBy: CallerRole.user,
      callId: 'c99',
    );

    expect(api.posts.length, 2);
    expect(api.posts[0].$1, '/api/calls/outcome');
    expect(api.posts[0].$2, {
      'partnerId': 'p1',
      'status': 'declined',
      'initiatedBy': 'partner',
    });
    expect(api.posts[1].$1, '/api/calls/outcome');
    expect(api.posts[1].$2, {
      'partnerId': 'p2',
      'status': 'missed',
      'initiatedBy': 'user',
      'callId': 'c99',
    });
  });

  testWidgets('IncomingRecordedCallScreen fires onTimeout after 15s instead of onDecline', (
    tester,
  ) async {
    var declines = 0;
    var timeouts = 0;
    const partner = ProfileModel(id: 'p1', name: 'Meera', isOnline: true);

    await tester.pumpWidget(
      MaterialApp(
        home: IncomingRecordedCallScreen(
          profile: partner,
          onAccept: () {},
          onDecline: () => declines++,
          onTimeout: () => timeouts++,
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 14));
    expect(declines, 0);
    expect(timeouts, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(declines, 0);
    expect(timeouts, 1);
  });

  testWidgets(
    'simulated incoming call sends /api/calls/outcome declined on Decline and missed on 10s timeout (no /call-log)',
    (tester) async {
      final h = await _pumpHome(tester);

      // 1st simulated ring at 7s -> user taps Decline -> status: declined.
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

      expect(h.api.posts.length, 1);
      expect(h.api.posts[0].$1, '/api/calls/outcome');
      expect(h.api.posts[0].$2, {
        'partnerId': 'p1',
        'status': 'declined',
        'initiatedBy': 'partner',
      });

      // 2nd simulated ring 15s later -> 10s ring timeout -> status: missed.
      await tester.pump(const Duration(seconds: 15));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.byKey(const ValueKey('incoming-recorded-call-screen')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(milliseconds: 300));

      expect(h.api.posts.length, 2);
      expect(h.api.posts[1].$1, '/api/calls/outcome');
      expect(h.api.posts[1].$2, {
        'partnerId': 'p1',
        'status': 'missed',
        'initiatedBy': 'partner',
      });
      expect(
        h.api.posts.any((p) => p.$1.contains('/call-log')),
        isFalse,
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'real incoming call reject emits call:respond(accept: false) and never calls /api/calls/outcome',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: false);
      final transport = _Transport();
      final socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      socket.connect();
      transport.server('connect');
      final engine = _Engine();
      final bloc = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
      );
      addTearDown(() async {
        await bloc.close();
        socket.dispose();
        await engine.dispose();
      });

      transport.server('call:incoming', {
        'callId': 'real_inc_1',
        'channel': 'real_ch_1',
        'caller': {'_id': 'p1', 'name': 'Meera'},
      });
      await Future<void>.delayed(Duration.zero);
      bloc.add(const RealCallDeclinePressed());
      await Future<void>.delayed(Duration.zero);

      expect(transport.emits.length, 1);
      expect(transport.emits.single.$1, 'call:respond');
      expect(transport.emits.single.$2, {
        'callId': 'real_inc_1',
        'accept': false,
      });
      transport.acks.single(<String, dynamic>{});
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.status, RealCallStatus.idle);
    },
  );
}
