import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/media/microphone_service.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/permission_repository.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:mitra_user_app/features/real_call/view/real_call_screen.dart';
import 'package:mitra_user_app/features/video_call/view/video_call_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _partner = ProfileModel(id: 'p1', name: 'Meera');

class _FakeApi extends Fake implements ApiService {
  int eligibilityChecks = 0;
  bool hasEnoughDiamonds = true;
  final List<Object?> stopBodies = [];

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    if (path.endsWith('/agora-publisher/stop')) {
      stopBodies.add(data);
      return const ApiResponse(statusCode: 200, data: {'success': true});
    }
    if (path == '/api/calls/agora-token') {
      return const ApiResponse(
        statusCode: 200,
        data: {
          'callId': 'call7',
          'channel': 'ch1',
          'token': 'viewer-token',
          'uid': 5,
          'publisherUid': 7,
        },
      );
    }
    if (path.endsWith('/check-eligibility')) {
      eligibilityChecks++;
      return ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': hasEnoughDiamonds},
      );
    }
    return const ApiResponse(statusCode: 200, data: {'success': true});
  }
}

class _FakeTransport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  final List<(String, Map<dynamic, dynamic>)> emits = [];
  final List<void Function(dynamic)> acks = [];
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      (handlers[event] ??= []).add(handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {
    emits.add((event, data as Map));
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

class _FakeEngine implements RealCallEngine {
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
  Future<void> setMuted(bool muted) async {}

  @override
  Future<void> switchCamera() async {}

  @override
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  }) async => log.add('view $channel');

  @override
  Future<void> leaveViewer() async => log.add('leaveViewer');

  @override
  Future<void> setRemoteAudioMuted(bool muted) async {}

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() async {}
}

class _FakePermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.permanentlyDenied;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.permanentlyDenied;
}

class _FakeGrantedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.granted;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.granted;
}

class _FakeMic extends MicrophoneService {
  @override
  Future<bool> start() async => false;

  @override
  Future<void> stop() async {}
}

void main() {
  group('59s Continue Call dialog — VideoCallScreen', () {
    late _FakeApi api;
    late _FakeTransport transport;
    late _FakeEngine engine;
    late ChatSocketService socket;
    late SharedPreferences prefs;
    late TokenManager tokens;
    late List<String> events;

    Future<void> pumpVideoCall(
      WidgetTester tester, {
      bool isFreeCall = false,
      Duration maxCallDuration = const Duration(seconds: 59),
      Duration continuePromptTimeout = const Duration(seconds: 15),
      Future<int?> Function(BuildContext)? openPurchaseDialog,
      ValueChanged<int>? onDiamondBalanceUpdated,
    }) async {
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(
              value: PermissionRepository(
                service: _FakePermissions(),
                prefs: prefs,
              ),
            ),
            RepositoryProvider.value(value: tokens),
            RepositoryProvider.value(value: DiscoverRepository(apiService: api)),
            RepositoryProvider.value(
              value: RealCallRepository(socket: socket, tokenManager: tokens),
            ),
            RepositoryProvider<RealCallEngine>.value(value: engine),
          ],
          child: MaterialApp(
            home: VideoCallScreen(
              profile: _partner,
              isFreeCall: isFreeCall,
              maxCallDuration: maxCallDuration,
              continuePromptTimeout: continuePromptTimeout,
              microphone: _FakeMic(),
              openPurchaseDialog: openPurchaseDialog,
              onDiamondBalanceUpdated: onDiamondBalanceUpdated,
              onEnd: () => events.add('end'),
              onPlaybackStarted: () => events.add('started'),
              onPlaybackFailed: () => events.add('failed'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      engine.push(const RealCallJoined());
      await tester.pump();
      transport.acks.last(<String, dynamic>{});
      engine.push(const RealCallRemoteJoined(7));
      await tester.pump();
      expect(events, ['started']);
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'u1', isGuest: true);
      api = _FakeApi();
      transport = _FakeTransport();
      engine = _FakeEngine();
      events = [];
      socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      socket.connect();
      transport.server('connect');
    });

    tearDown(() => socket.dispose());

    testWidgets(
      'shows Continue Call dialog at 59s without disconnecting Agora or calling stopPublisher',
      (tester) async {
        await pumpVideoCall(tester);

        await tester.pump(const Duration(seconds: 59));
        await tester.pump();

        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('video-call-partner-agora-view')),
          findsOneWidget,
        );
        expect(events, ['started']);
        expect(engine.log.contains('leaveViewer'), isFalse);
        expect(api.stopBodies, isEmpty);
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Continue Call checks eligibility, keeps Agora connected, and restarts 59s timer',
      (tester) async {
        api.hasEnoughDiamonds = true;
        await pumpVideoCall(tester);

        // First 59s mark.
        await tester.pump(const Duration(seconds: 59));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('continue-call-confirm-button')),
        );
        await tester.pump();
        await tester.pump();

        expect(api.eligibilityChecks, 1);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(events, ['started']);
        expect(engine.log.contains('leaveViewer'), isFalse);
        expect(api.stopBodies, isEmpty);
        expect(
          find.byKey(const ValueKey('video-call-partner-agora-view')),
          findsOneWidget,
        );

        // Timer reset to another full 59s: still active at 58s, prompts again at 59s.
        await tester.pump(const Duration(seconds: 58));
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'insufficient balance opens Purchase Diamonds dialog and continues after purchase',
      (tester) async {
        api.hasEnoughDiamonds = false;
        var purchaseCalls = 0;
        int? updatedBalance;

        await pumpVideoCall(
          tester,
          onDiamondBalanceUpdated: (b) => updatedBalance = b,
          openPurchaseDialog: (_) async {
            purchaseCalls++;
            api.hasEnoughDiamonds = true;
            return 250;
          },
        );

        await tester.pump(const Duration(seconds: 59));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('continue-call-confirm-button')),
        );
        await tester.pump();
        await tester.pump();

        expect(purchaseCalls, 1);
        expect(updatedBalance, 250);
        // Initial check + post-purchase re-check.
        expect(api.eligibilityChecks, 2);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(events, ['started']);
        expect(engine.log.contains('leaveViewer'), isFalse);
        expect(api.stopBodies, isEmpty);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'insufficient balance ends call cleanly if Purchase Diamonds dialog is dismissed',
      (tester) async {
        api.hasEnoughDiamonds = false;
        var purchaseCalls = 0;

        await pumpVideoCall(
          tester,
          openPurchaseDialog: (_) async {
            purchaseCalls++;
            return null;
          },
        );

        await tester.pump(const Duration(seconds: 59));
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('continue-call-confirm-button')),
        );
        await tester.pump();
        await tester.pump();

        expect(purchaseCalls, 1);
        expect(events, ['started', 'end']);
        expect(engine.log.last, 'leaveViewer');
        expect(api.stopBodies, [
          {'callId': 'call7'},
        ]);
        expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));
        transport.acks.last(<String, dynamic>{});

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'first free 30s call ends immediately at 30s without Continue Call dialog',
      (tester) async {
        await pumpVideoCall(
          tester,
          isFreeCall: true,
          maxCallDuration: const Duration(seconds: 30),
        );

        await tester.pump(const Duration(seconds: 29));
        expect(events, ['started']);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);

        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(events, ['started', 'end']);
        expect(engine.log.last, 'leaveViewer');
        expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));
        transport.acks.last(<String, dynamic>{});

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'server call:ended dismisses open Continue Call dialog cleanly without sending call:end',
      (tester) async {
        await pumpVideoCall(tester);

        await tester.pump(const Duration(seconds: 59));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        transport.server('call:ended', {
          'callId': 'call7',
          'durationSeconds': 60,
          'reason': 'max_duration',
        });
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(events, ['started', 'end']);
        expect(engine.log.last, 'leaveViewer');
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);

        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  group('59s Continue Call dialog — RealCallBloc & RealCallScreen', () {
    late _FakeApi api;
    late _FakeTransport transport;
    late _FakeEngine engine;
    late ChatSocketService socket;
    late SharedPreferences prefs;
    late TokenManager tokens;
    late RealCallBloc bloc;

    Future<void> pumpRealCall(
      WidgetTester tester, {
      bool isFreeCall = false,
      Duration realCallDuration = const Duration(seconds: 59),
      Duration freeCallDuration = const Duration(seconds: 30),
      Duration continuePromptTimeout = const Duration(seconds: 15),
      Future<int?> Function(BuildContext)? openPurchaseDialog,
    }) async {
      bloc = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _FakeGrantedPermissions(),
        realCallDuration: realCallDuration,
        freeCallDuration: freeCallDuration,
        continuePromptTimeout: continuePromptTimeout,
      );

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: DiscoverRepository(apiService: api)),
          ],
          child: BlocProvider.value(
            value: bloc,
            child: MaterialApp(
              home: RealCallScreen(
                engine: engine,
                continuePromptTimeout: continuePromptTimeout,
                openPurchaseDialog: openPurchaseDialog,
              ),
            ),
          ),
        ),
      );

      bloc.add(RealCallRequested(_partner, isFreeCall: isFreeCall));
      await tester.pump();
      await tester.pump();
      transport.acks.single({
        'call': {'_id': 'call1'},
        'channel': 'call1',
        'token': 'agora-token',
      });
      await tester.pump();
      transport.server('call:accepted', {
        'callId': 'call1',
        'channel': 'call1',
      });
      await tester.pump();
      engine.push(const RealCallJoined());
      await tester.pump();
      await tester.pump();
      transport.acks.last(<String, dynamic>{});
      await tester.pump();
      expect(bloc.state.status, RealCallStatus.active);
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
      api = _FakeApi();
      transport = _FakeTransport();
      engine = _FakeEngine();
      socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      socket.connect();
      transport.server('connect');
    });

    tearDown(() async {
      await bloc.close();
      socket.dispose();
    });

    testWidgets(
      'normal RealCall opens Continue Call dialog once at 59s, keeps Agora active, and restarts timer on Continue',
      (tester) async {
        await pumpRealCall(tester);

        await tester.pump(const Duration(seconds: 58));
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(bloc.state.status, RealCallStatus.active);

        await tester.pump(const Duration(seconds: 1));
        await tester.pump();

        expect(bloc.state.continueCallNotice, 1);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);
        expect(bloc.state.status, RealCallStatus.active);
        expect(engine.log.contains('leave'), isFalse);
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);

        // Even after extra ticks before timeout, duplicate dialog is never opened.
        await tester.pump(const Duration(seconds: 5));
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('continue-call-confirm-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(api.eligibilityChecks, 1);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(bloc.state.status, RealCallStatus.active);
        expect(engine.log.contains('leave'), isFalse);

        // Next 59s cycle prompts again once timer restarts.
        await tester.pump(const Duration(seconds: 58));
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(bloc.state.continueCallNotice, 2);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        bloc.add(const RealCallEndPressed());
        await tester.pump();
        transport.acks.last({'call': {}});
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'RealCall Continue Call handles insufficient balance + Purchase Diamonds without premature timeout',
      (tester) async {
        api.hasEnoughDiamonds = false;
        final purchaseCompleter = Completer<int?>();
        await pumpRealCall(
          tester,
          continuePromptTimeout: const Duration(seconds: 15),
          openPurchaseDialog: (_) => purchaseCompleter.future,
        );

        await tester.pump(const Duration(seconds: 59));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('continue-call-confirm-button')),
        );
        await tester.pump();
        await tester.pump();

        // Simulate user taking longer than the 15s dialog timeout to complete purchase.
        await tester.pump(const Duration(seconds: 25));
        expect(bloc.state.status, RealCallStatus.active);
        expect(engine.log.contains('leave'), isFalse);
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);

        api.hasEnoughDiamonds = true;
        purchaseCompleter.complete(300);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(bloc.state.status, RealCallStatus.active);
        expect(engine.log.contains('leave'), isFalse);
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);

        bloc.add(const RealCallEndPressed());
        await tester.pump();
        transport.acks.last({'call': {}});
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'RealCall End Call on Continue Call dialog disconnects Agora and suppresses duplicate post-call prompt',
      (tester) async {
        await pumpRealCall(tester);

        await tester.pump(const Duration(seconds: 59));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('continue-call-end-button')));
        await tester.pump();
        transport.acks.last({'call': {}});
        await tester.pump();

        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.suppressPostCallContinue, isTrue);
        expect(engine.log.last, 'leave');
        expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'RealCall Continue Call dialog timeout automatically ends call cleanly',
      (tester) async {
        await pumpRealCall(tester);

        await tester.pump(const Duration(seconds: 59));
        await tester.pump();
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);

        await tester.pump(const Duration(seconds: 15));
        await tester.pump();
        transport.acks.last({'call': {}});
        await tester.pump();

        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.suppressPostCallContinue, isTrue);
        expect(engine.log.last, 'leave');
        expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'first free RealCall still ends at freeCallDuration with NO Continue Call dialog',
      (tester) async {
        await pumpRealCall(tester, isFreeCall: true);

        await tester.pump(const Duration(seconds: 29));
        expect(bloc.state.status, RealCallStatus.active);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);

        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        transport.acks.last({'call': {}});
        await tester.pump();

        expect(bloc.state.continueCallNotice, 0);
        expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
        expect(bloc.state.status, RealCallStatus.idle);
        expect(engine.log.last, 'leave');

        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
