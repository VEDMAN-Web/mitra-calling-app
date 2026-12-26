import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/constants/app_strings.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:mitra_user_app/features/real_call/view/real_call_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _partner = ProfileModel(id: 'p1', name: 'Meera', isReal: true);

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
  Future<void> setVideoEnabled(bool enabled) async {}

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

class _GrantedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.granted;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.granted;
}

void main() {
  late _FakeTransport transport;
  late _FakeEngine engine;
  late ChatSocketService socket;
  late TokenManager tokens;
  late RealCallBloc bloc;

  Future<void> pumpRealCall(
    WidgetTester tester, {
    int? initialBalance,
    bool incoming = false,
    Map<String, dynamic>? acceptedPayload,
    Map<String, dynamic>? respondAckPayload,
    Future<int?> Function(BuildContext)? openPurchaseDialog,
  }) async {
    bloc = RealCallBloc(
      repository: RealCallRepository(socket: socket, tokenManager: tokens),
      engine: engine,
      permissions: _GrantedPermissions(),
      currentDiamondBalance: () => initialBalance,
    );

    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: MaterialApp(
          home: RealCallScreen(
            engine: engine,
            openPurchaseDialog: openPurchaseDialog,
          ),
        ),
      ),
    );

    if (incoming) {
      transport.server('call:incoming', {
        'callId': 'call1',
        'channel': 'call1',
        'caller': {'id': 'p1', 'name': 'Meera', 'avatarUrl': ''},
      });
      await tester.pump();
      bloc.add(const RealCallAcceptPressed());
      await tester.pump();
      await tester.pump();
      transport.acks.single({
        'token': 'agora-token',
        ...?respondAckPayload,
      });
      await tester.pump();
    } else {
      bloc.add(const RealCallRequested(_partner));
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
        ...?acceptedPayload,
      });
      await tester.pump();
    }

    engine.push(const RealCallJoined());
    await tester.pump();
    await tester.pump();
    transport.acks.last(<String, dynamic>{});
    await tester.pump();
    expect(bloc.state.status, RealCallStatus.active);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tokens = TokenManager(prefs);
    await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: false);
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
    'RealCall hides timer when balance > 100 and reveals it once balance drops <= 100',
    (tester) async {
      await pumpRealCall(tester, initialBalance: 140);

      expect(bloc.state.showTimer, isFalse);
      expect(find.byKey(const ValueKey('real-call-status')), findsNothing);

      // Deduction keeps balance at 120 (> 100): timer stays hidden.
      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 20,
        'diamondBalance': 120,
        'chunkSeconds': 60,
        'showTimer': false,
      });
      await tester.pump();

      expect(bloc.state.showTimer, isFalse);
      expect(find.byKey(const ValueKey('real-call-status')), findsNothing);

      // Deduction drops balance to 100 (<= 100): timer becomes visible live.
      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 20,
        'diamondBalance': 100,
        'chunkSeconds': 60,
        'showTimer': true,
      });
      await tester.pump();
      await tester.pump();

      expect(bloc.state.showTimer, isTrue);
      expect(find.byKey(const ValueKey('real-call-status')), findsOneWidget);

      bloc.add(const RealCallEndPressed());
      await tester.pump();
      transport.acks.last({'call': {}});
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Incoming RealCall respects showTimer=false from call:respond ack',
    (tester) async {
      await pumpRealCall(
        tester,
        incoming: true,
        respondAckPayload: {'showTimer': false, 'diamondBalance': 160},
      );

      expect(bloc.state.showTimer, isFalse);
      expect(find.byKey(const ValueKey('real-call-status')), findsNothing);

      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 20,
        'diamondBalance': 100,
        'chunkSeconds': 60,
        'showTimer': true,
      });
      await tester.pump();
      await tester.pump();

      expect(bloc.state.showTimer, isTrue);
      expect(find.byKey(const ValueKey('real-call-status')), findsOneWidget);

      bloc.add(const RealCallEndPressed());
      await tester.pump();
      transport.acks.last({'call': {}});
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'RealCall shows Low-Diamond dialog once when <= 20 diamonds remain and Continue keeps call alive',
    (tester) async {
      await pumpRealCall(tester, initialBalance: 60);

      expect(bloc.state.showTimer, isTrue);
      expect(find.byKey(const ValueKey('real-call-status')), findsOneWidget);

      // Backend sends both updated call:diamonds_deducted and call:low_diamonds.
      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 20,
        'diamondBalance': 20,
        'chunkSeconds': 60,
        'showTimer': true,
        'isLowDiamonds': true,
        'lowDiamondThreshold': 20,
      });
      transport.server('call:low_diamonds', {
        'callId': 'call1',
        'diamondBalance': 20,
        'requiredDiamonds': 20,
        'message': 'Tamari pase 20 diamond baki che, continue karvu che?',
      });
      await tester.pump();
      await tester.pump();

      expect(bloc.state.lowDiamondNotice, 1);
      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsOneWidget,
      );
      expect(find.text(AppStrings.lowDiamondsSubtitle(20)), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('low-diamond-continue-button')),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsNothing,
      );
      expect(bloc.state.status, RealCallStatus.active);
      expect(engine.log.contains('leave'), isFalse);
      expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);
      expect(
        transport.emits.where((e) => e.$1 == 'call:decline_continue'),
        isEmpty,
      );

      bloc.add(const RealCallEndPressed());
      await tester.pump();
      transport.acks.last({'call': {}});
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Low-Diamond dialog End Call emits call:end and disconnects Agora',
    (tester) async {
      await pumpRealCall(tester, initialBalance: 40);

      transport.server('call:low_diamonds', {
        'callId': 'call1',
        'diamondBalance': 20,
        'requiredDiamonds': 20,
        'message': 'Tamari pase 20 diamond baki che, continue karvu che?',
      });
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('low-diamond-end-button')));
      await tester.pump();
      transport.acks.last({'call': {}});
      await tester.pump();

      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsNothing,
      );
      expect(bloc.state.status, RealCallStatus.idle);
      expect(engine.log.last, 'leave');
      expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Low-Diamond dialog Recharge updates balance, hides timer above 100, and keeps call active',
    (tester) async {
      await pumpRealCall(
        tester,
        initialBalance: 40,
        openPurchaseDialog: (_) async => 220,
      );

      transport.server('call:low_diamonds', {
        'callId': 'call1',
        'diamondBalance': 20,
        'requiredDiamonds': 20,
      });
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('low-diamond-recharge-button')),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsNothing,
      );
      expect(bloc.state.status, RealCallStatus.active);
      expect(bloc.state.diamondBalance, 220);
      expect(bloc.state.showTimer, isFalse);
      expect(find.byKey(const ValueKey('real-call-status')), findsNothing);
      expect(engine.log.contains('leave'), isFalse);
      expect(
        transport.emits.where((e) => e.$1 == 'call:decline_continue'),
        isEmpty,
      );

      bloc.add(const RealCallEndPressed());
      await tester.pump();
      transport.acks.last({'call': {}});
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'User EndPressed cuts call and leaves Agora immediately without waiting for server ack',
    (tester) async {
      await pumpRealCall(tester, initialBalance: 60);

      bloc.add(const RealCallEndPressed());
      await tester.pump();

      // Local UI and Agora cut immediately even before call:end ack completes.
      expect(bloc.state.status, RealCallStatus.idle);
      expect(engine.log.last, 'leave');
      expect(transport.emits.last.$1, 'call:end');
      expect(transport.emits.last.$2, {'callId': 'call1'});

      transport.acks.last({'call': {}});
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Partner leaving Agora channel (RealCallRemoteLeft) cuts active real call on user side',
    (tester) async {
      await pumpRealCall(tester, initialBalance: 60);

      engine.push(const RealCallRemoteJoined(42));
      await tester.pump();
      expect(bloc.state.remoteUid, 42);

      engine.push(const RealCallRemoteLeft(42));
      await tester.pump();

      expect(bloc.state.status, RealCallStatus.idle);
      expect(engine.log.last, 'leave');
      expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));
      transport.acks.last({'call': {}});
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Server call:ended with nested call._id cuts the call on user side',
    (tester) async {
      await pumpRealCall(tester, initialBalance: 60);

      transport.server('call:ended', {
        'call': {'_id': 'call1'},
        'durationSeconds': 12,
        'reason': 'hangup',
      });
      await tester.pump();

      expect(bloc.state.status, RealCallStatus.idle);
      expect(engine.log.last, 'leave');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '70->50->30->10 Continue then server call:ended (out_of_diamonds) closes entire RealCallScreen and leaves Agora',
    (tester) async {
      bloc = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
        currentDiamondBalance: () => 70,
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const ValueKey('open-call'),
                    onPressed: () => Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BlocProvider.value(
                          value: bloc,
                          child: RealCallScreen(engine: engine),
                        ),
                      ),
                    ),
                    child: const Text('Home'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-call')));
      await tester.pumpAndSettle();

      bloc.add(const RealCallRequested(_partner));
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
      expect(find.byKey(const ValueKey('real-call-screen')), findsOneWidget);

      // 0:00 -> 50, 1:00 -> 30, 2:00 -> 10 (low-diamond popup).
      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 20,
        'diamondBalance': 50,
      });
      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 20,
        'diamondBalance': 30,
      });
      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 20,
        'diamondBalance': 10,
        'showTimer': true,
        'isLowDiamonds': true,
      });
      transport.server('call:low_diamonds', {
        'callId': 'call1',
        'diamondBalance': 10,
        'requiredDiamonds': 20,
      });
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsOneWidget,
      );

      // User taps Continue.
      await tester.tap(
        find.byKey(const ValueKey('low-diamond-continue-button')),
      );
      await tester.pump();
      await tester.pump();
      expect(bloc.state.status, RealCallStatus.active);

      // Backend stops call at 3:05 with out_of_diamonds (also test List-wrapped payload).
      transport.server('call:ended', [
        {
          'callId': 'call1',
          'durationSeconds': 185,
          'reason': 'out_of_diamonds',
        },
      ]);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(bloc.state.status, RealCallStatus.idle);
      expect(engine.log.last, 'leave');
      expect(find.byKey(const ValueKey('real-call-screen')), findsNothing);
      expect(find.byKey(const ValueKey('open-call')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'call:ended while Low-Diamond and nested Purchase dialogs are open closes ALL dialogs and entire call screen',
    (tester) async {
      final purchaseCompleter = Completer<int?>();
      bloc = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
        currentDiamondBalance: () => 40,
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const ValueKey('home-root'),
                    onPressed: () => Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BlocProvider.value(
                          value: bloc,
                          child: RealCallScreen(
                            engine: engine,
                            openPurchaseDialog: (dialogCtx) => showDialog<int>(
                              context: dialogCtx,
                              builder: (_) => AlertDialog(
                                key: const ValueKey('nested-purchase-dialog'),
                                content: ElevatedButton(
                                  onPressed: () => Navigator.of(dialogCtx).pop(),
                                  child: const Text('Buying'),
                                ),
                              ),
                            ).whenComplete(() {
                              if (!purchaseCompleter.isCompleted) {
                                purchaseCompleter.complete(null);
                              }
                            }),
                          ),
                        ),
                      ),
                    ),
                    child: const Text('Home'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('home-root')));
      await tester.pumpAndSettle();

      bloc.add(const RealCallRequested(_partner));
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

      transport.server('call:low_diamonds', {
        'callId': 'call1',
        'diamondBalance': 20,
        'requiredDiamonds': 20,
      });
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('low-diamond-recharge-button')),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('nested-purchase-dialog')),
        findsOneWidget,
      );

      // Server emits call:ended without callId while both dialogs are stacked.
      transport.server('call:ended', {
        'durationSeconds': 185,
        'reason': 'out_of_diamonds',
      });
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(bloc.state.status, RealCallStatus.idle);
      expect(engine.log.last, 'leave');
      expect(
        find.byKey(const ValueKey('nested-purchase-dialog')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('real-call-screen')), findsNothing);
      expect(find.byKey(const ValueKey('home-root')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Partner->User incoming call accepted then call:ended (out_of_diamonds) closes call screen and leaves Agora',
    (tester) async {
      bloc = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
        currentDiamondBalance: () => 40,
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const ValueKey('incoming-home-root'),
                    onPressed: () => Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BlocProvider.value(
                          value: bloc,
                          child: RealCallScreen(engine: engine),
                        ),
                      ),
                    ),
                    child: const Text('Home'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('incoming-home-root')));
      await tester.pumpAndSettle();

      transport.server('call:incoming', {
        'callId': 'inc_call_1',
        'channel': 'chan_inc_1',
        'caller': {'id': 'p1', 'name': 'Meera', 'avatarUrl': ''},
      });
      await tester.pump();
      await tester.pump();
      expect(bloc.state.status, RealCallStatus.incoming);

      await tester.tap(find.byKey(const ValueKey('real-call-accept')));
      await tester.pump();
      await tester.pump();
      transport.acks.single({
        'token': 'agora-inc-token',
        'uid': 4455,
      });
      await tester.pump();
      engine.push(const RealCallJoined());
      await tester.pump();
      await tester.pump();
      transport.acks.last(<String, dynamic>{});
      await tester.pump();

      expect(bloc.state.status, RealCallStatus.active);
      expect(
        engine.log.where((l) => l.startsWith('join')).single,
        'join',
      );
      expect(find.byKey(const ValueKey('real-call-screen')), findsOneWidget);

      transport.server('call:low_diamonds', {
        'callId': 'inc_call_1',
        'diamondBalance': 10,
        'requiredDiamonds': 20,
      });
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('low-diamond-continue-button')),
      );
      await tester.pump();
      await tester.pump();

      // Backend terminates Partner->User incoming call on out_of_diamonds.
      transport.server('call:ended', {
        'callId': 'inc_call_1',
        'durationSeconds': 185,
        'reason': 'out_of_diamonds',
      });
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.lastEndReason, 'out_of_diamonds');
      expect(engine.log.last, 'leave');
      expect(find.byKey(const ValueKey('real-call-screen')), findsNothing);
      expect(find.byKey(const ValueKey('incoming-home-root')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Low-Diamond dialog Close (X) emits call:decline_continue without cutting call immediately, then call:ended closes screen at minute end',
    (tester) async {
      await pumpRealCall(tester, initialBalance: 40);

      transport.server('call:low_diamonds', {
        'callId': 'call1',
        'diamondBalance': 20,
        'requiredDiamonds': 20,
      });
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('low-diamond-close-button')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('low-diamond-close-button')),
      );
      await tester.pump();
      await tester.pump();

      // Popup closes, current minute stays running, and call:decline_continue is emitted.
      expect(
        find.byKey(const ValueKey('low-diamond-call-dialog')),
        findsNothing,
      );
      expect(bloc.state.status, RealCallStatus.active);
      expect(engine.log.contains('leave'), isFalse);
      expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);
      final declineEmits =
          transport.emits.where((e) => e.$1 == 'call:decline_continue').toList();
      expect(declineEmits, hasLength(1));
      expect(declineEmits.single.$2, {'callId': 'call1'});

      // Complete the call:decline_continue ack.
      transport.acks.last({'ok': true});
      await tester.pump();

      // At the end of the minute, backend ends with out_of_diamonds.
      transport.server('call:ended', {
        'callId': 'call1',
        'durationSeconds': 120,
        'reason': 'out_of_diamonds',
      });
      await tester.pump();
      await tester.pump();

      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.lastEndReason, 'out_of_diamonds');
      expect(engine.log.last, 'leave');

      await tester.pumpWidget(const SizedBox());
    },
  );
}
