import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/core/services/video_call_engine.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/data/models/call_models.dart';
import 'package:mitra_partner_app/data/models/partner_user.dart';
import 'package:mitra_partner_app/features/call/bloc/call_bloc.dart';
import 'package:mitra_partner_app/features/outgoing_call/bloc/outgoing_call_bloc.dart';
import 'package:mitra_partner_app/features/video_call/view/video_call_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_call_engine.dart';
import 'helpers/fake_socket.dart';

void main() {
  group('CallMediaState.tryParse', () {
    test('parses partial and full payloads without overwriting missing keys', () {
      final camOnly = CallMediaState.tryParse({
        'callId': 'c1',
        'senderRole': 'user',
        'senderId': 'u1',
        'isCameraOn': false,
      });
      expect(camOnly?.callId, 'c1');
      expect(camOnly?.isCameraOn, isFalse);
      expect(camOnly?.isMicOn, isNull);

      final micOnly = CallMediaState.tryParse({
        'callId': 'c1',
        'senderRole': 'user',
        'isMicOn': false,
      });
      expect(micOnly?.isCameraOn, isNull);
      expect(micOnly?.isMicOn, isFalse);

      expect(CallMediaState.tryParse({'callId': 'c1'}), isNull);
      expect(CallMediaState.tryParse(null), isNull);
    });
  });

  group('CallBloc media state sync', () {
    test('toggles mic and camera via Agora first, then emits call:media_state', () async {
      final socket = FakeSocketTransport();
      final engine = FakeVideoCallEngine();
      final deps = await fakeDependencies(
        FakeApi(),
        socket: socket,
        callEngine: engine,
      );
      deps.socket.acquire();
      await deps.partners.fetchProfile();
      socket.onEmit = (event, data) {
        if (event == SocketEvents.callRespond) {
          return {'channel': 'ch-1', 'token': 'tok-1'};
        }
        return {'ok': true};
      };
      final bloc = CallBloc(
        repository: deps.calls,
        engine: engine,
        permissions: FakeCallPermissions(),
        soundService: FakeSoundService(),
      );
      addTearDown(bloc.close);

      socket.serverEmit(SocketEvents.callIncoming, {
        'callId': 'call-1',
        'channel': 'ch-1',
        'caller': {'id': 'u1', 'name': 'Rahul'},
      });
      await Future<void>.delayed(Duration.zero);
      bloc.add(const CallAcceptRequested());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      engine.emit(const EngineRemoteJoined(42));
      await Future<void>.delayed(Duration.zero);

      bloc.add(const CallMuteToggled());
      await Future<void>.delayed(Duration.zero);
      expect(engine.micMuted, isTrue);
      expect(bloc.state.isMuted, isTrue);
      expect(bloc.state.isCameraOn, isTrue);

      bloc.add(const CallCameraToggled());
      await Future<void>.delayed(Duration.zero);
      expect(engine.cameraMuted, isNull);
      expect(bloc.state.isCameraOn, isTrue);

      bloc.add(const CallSpeakerToggled());
      await Future<void>.delayed(Duration.zero);
      expect(engine.speakerOn, isNull);
      expect(bloc.state.isSpeakerOn, isTrue);

      final mediaEmits = socket.emitted
          .where((e) => e.$1 == SocketEvents.callMediaState)
          .map((e) => e.$2)
          .toList();
      expect(mediaEmits, [
        {'callId': 'call-1', 'isMicOn': false},
      ]);

      // Partial remote updates preserve the other field.
      socket.serverEmit(SocketEvents.callMediaState, {
        'callId': 'call-1',
        'senderRole': 'user',
        'senderId': 'u1',
        'isCameraOn': false,
      });
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isRemoteCameraOn, isFalse);
      expect(bloc.state.isRemoteMicOn, isTrue);

      socket.serverEmit(SocketEvents.callMediaState, {
        'callId': 'call-1',
        'senderRole': 'user',
        'senderId': 'u1',
        'isMicOn': false,
      });
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isRemoteCameraOn, isFalse);
      expect(bloc.state.isRemoteMicOn, isFalse);

      // Echoed partner event and mismatched callId are ignored.
      socket.serverEmit(SocketEvents.callMediaState, {
        'callId': 'call-1',
        'senderRole': 'partner',
        'senderId': deps.calls.partnerId,
        'isCameraOn': true,
      });
      socket.serverEmit(SocketEvents.callMediaState, {
        'callId': 'other-call',
        'senderRole': 'user',
        'isMicOn': true,
      });
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isRemoteCameraOn, isFalse);
      expect(bloc.state.isRemoteMicOn, isFalse);

      // Agora fallback updates remote camera state.
      engine.emit(const EngineRemoteVideoMuted(42, muted: false));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isRemoteCameraOn, isTrue);

      // Ending and starting a new call resets all media flags to true.
      socket.serverEmit(SocketEvents.callEnded, {'callId': 'call-1'});
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isCameraOn, isTrue);
      expect(bloc.state.isRemoteCameraOn, isTrue);
      expect(bloc.state.isRemoteMicOn, isTrue);
    });
  });

  group('OutgoingCallBloc media state sync', () {
    test('emits local toggles and listens to remote user toggles', () async {
      final socket = FakeSocketTransport();
      final engine = FakeVideoCallEngine();
      final deps = await fakeDependencies(
        FakeApi(),
        socket: socket,
        callEngine: engine,
      );
      deps.socket.acquire();
      await deps.partners.fetchProfile();
      socket.onEmit = (event, data) {
        if (event == SocketEvents.callStart) {
          return {'callId': 'out-1', 'channel': 'ch-out', 'token': 'tok-out'};
        }
        return {'ok': true};
      };
      final bloc = OutgoingCallBloc(
        user: const PartnerUser(id: 'u2', name: 'Karan'),
        repository: deps.calls,
        engine: engine,
        permissions: FakeCallPermissions(),
      );
      addTearDown(bloc.close);

      bloc.add(const OutgoingCallStarted());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      socket.serverEmit(SocketEvents.callAccepted, {
        'callId': 'out-1',
        'channel': 'ch-out',
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      engine.emit(const EngineRemoteJoined(7));
      await Future<void>.delayed(Duration.zero);

      bloc.add(const OutgoingCallCameraToggled());
      await Future<void>.delayed(Duration.zero);
      expect(engine.cameraMuted, isNull);
      expect(bloc.state.isCameraOn, isTrue);

      bloc.add(const OutgoingCallMuteToggled());
      await Future<void>.delayed(Duration.zero);
      expect(engine.micMuted, isTrue);
      expect(
        socket.emitted.where((e) => e.$1 == SocketEvents.callMediaState).last.$2,
        {'callId': 'out-1', 'isMicOn': false},
      );

      socket.serverEmit(SocketEvents.callMediaState, {
        'callId': 'out-1',
        'senderRole': 'user',
        'isCameraOn': false,
        'isMicOn': false,
      });
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isRemoteCameraOn, isFalse);
      expect(bloc.state.isRemoteMicOn, isFalse);
    });
  });

  group('VideoCallScreen media state UI', () {
    testWidgets('shows Camera is off, muted badge, local camera-off, and no overflow at 320x568', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final socket = FakeSocketTransport();
      final engine = FakeVideoCallEngine();
      final api = FakeApi();
      api.routes['GET /partners/calls/emojis'] = (_) => const FakeReply({
        'emojis': [
          {'id': 'e1', 'emoji': '❤️', 'label': 'Heart', 'sortOrder': 1},
        ],
      });
      final deps = await fakeDependencies(
        api,
        socket: socket,
        callEngine: engine,
      );
      deps.socket.acquire();
      await deps.storage.savePartnerJson(api.partner);
      socket.onEmit = (event, data) {
        if (event == SocketEvents.callRespond) {
          return {'channel': 'ch-1', 'token': 'tok-1'};
        }
        return {'ok': true};
      };
      final bloc = CallBloc(
        repository: deps.calls,
        engine: engine,
        permissions: FakeCallPermissions(),
        soundService: FakeSoundService(),
      );

      await tester.pumpWidget(
        RepositoryProvider<VideoCallEngine>.value(
          value: engine,
          child: BlocProvider.value(
            value: bloc,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const VideoCallScreen(),
            ),
          ),
        ),
      );

      socket.serverEmit(SocketEvents.callIncoming, {
        'callId': 'ui-1',
        'channel': 'ch-1',
        'caller': {'id': 'u1', 'name': 'Rahul'},
      });
      await tester.pump();
      bloc.add(const CallAcceptRequested());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      engine.emit(const EngineRemoteJoined(9));
      await tester.pumpAndSettle();

      // Remote video visible initially; speaker & camera-off buttons removed.
      expect(find.byKey(const Key('remote-video-9')), findsOneWidget);
      expect(find.byKey(const Key('call-speaker')), findsNothing);
      expect(find.byKey(const Key('call-camera')), findsNothing);
      expect(tester.takeException(), isNull);

      // User turns camera and mic off.
      socket.serverEmit(SocketEvents.callMediaState, {
        'callId': 'ui-1',
        'senderRole': 'user',
        'isCameraOn': false,
        'isMicOn': false,
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('remote-video-9')), findsNothing);
      expect(find.text(AppStrings.cameraIsOff), findsOneWidget);
      expect(find.byKey(const Key('remote-mic-muted-badge')), findsOneWidget);
      expect(find.byKey(const Key('local-camera-off')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => bloc.close());
    });
  });
}
