import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/config/startup_popups.dart';
import 'package:mitra_user_app/core/media/microphone_service.dart';
import 'package:mitra_user_app/core/media/ringtone_service.dart';
import 'package:mitra_user_app/features/incoming_call/bloc/incoming_call_bloc.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/data/models/partner_videos_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/permission_repository.dart';
import 'package:mitra_user_app/features/video_call/bloc/video_call_bloc.dart';
import 'package:mitra_user_app/features/video_call/view/video_call_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _drive1 =
    'https://drive.google.com/file/d/19ISG3-0pdfoZ48wZK3bLxwquRM6dfFTk/view?usp=drivesdk';
const _drive2 = 'https://drive.google.com/file/d/second/view?usp=drivesdk';

class _Repo extends Fake implements DiscoverRepository {
  _Repo({this.fail = false, this.watchedFails = false});

  final bool fail;
  final bool watchedFails;
  final List<String> asked = [];
  final List<(String, String)> watched = [];

  @override
  Future<void> markVideoWatched(String partnerId, String url) async {
    watched.add((partnerId, url));
    if (watchedFails) throw const ApiException('Server error.');
  }

  @override
  Future<PartnerVideosResponse> getPartnerVideos(String partnerId) async {
    asked.add(partnerId);
    if (fail) throw const ApiException('Partner not found.');
    return const PartnerVideosResponse(
      id: 'p1',
      videos: [_drive1, _drive2, _drive2],
    );
  }
}

class _Permissions extends PermissionService {
  _Permissions(this.result);

  final PermissionResult result;
  final List<AppPermission> requested = [];

  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.denied;

  @override
  Future<PermissionResult> request(AppPermission permission) async {
    requested.add(permission);
    return result;
  }
}

class _Mic extends MicrophoneService {
  bool open = false;
  int starts = 0;
  int stops = 0;

  @override
  bool get isOpen => open;

  @override
  Future<bool> start() async {
    starts++;
    open = true;
    return true;
  }

  @override
  Future<void> stop() async {
    stops++;
    open = false;
  }
}

/// Records what the call screen sends to the call bloc.
class _CallBloc extends IncomingCallBloc {
  _CallBloc()
    : super(
        repository: _Repo(),
        ringtone: _Ringtone(),
        session: IncomingCallSession(),
      );

  final List<IncomingCallEvent> sent = [];

  @override
  void add(IncomingCallEvent event) {
    sent.add(event);
    super.add(event);
  }
}

class _Ringtone extends RingtoneService {
  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

/// Real response shape: one `video.url` per partner (or a broken one).
class _PerPartnerRepo extends Fake implements DiscoverRepository {
  _PerPartnerRepo(this.bodies);

  final Map<String, Object?> bodies;
  final List<String> asked = [];

  @override
  Future<PartnerVideosResponse> getPartnerVideos(String partnerId) async {
    asked.add(partnerId);
    return PartnerVideosResponse.fromJson(bodies[partnerId]);
  }
}

void main() {
  group('Partner videos response', () {
    test('picks one video by index, as a playable Drive URL', () {
      final r = PartnerVideosResponse.fromJson({
        '_id': 'p1',
        'videos': [_drive1, _drive2, _drive2],
      });
      expect(r.id, 'p1');
      expect(r.videos.length, 3);
      expect(
        r.videoUrlAt(0),
        'https://drive.usercontent.google.com/download?id=19ISG3-0pdfoZ48wZK3bLxwquRM6dfFTk&export=download&confirm=t',
      );
      expect(r.videoUrlAt(1), contains('id=second'));
      expect(r.videoUrlAt(3), isNull);
      expect(r.videoUrlAt(-1), isNull);
    });

    test('no / bad videos are safe', () {
      expect(
        PartnerVideosResponse.fromJson({'_id': 'p1'}).videoUrlAt(0),
        isNull,
      );
      expect(
        PartnerVideosResponse.fromJson({
          'videos': [null, 3, ''],
        }).videoUrlAt(0),
        isNull,
      );
      expect(
        () => PartnerVideosResponse.fromJson('nope'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('VideoCallBloc', () {
    test(
      'asks for the accepted partner id and keeps the first video',
      () async {
        final repo = _Repo();
        final bloc = VideoCallBloc(repository: repo, partnerId: 'p1')
          ..add(const VideoCallStarted());
        await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.ready);
        expect(repo.asked, ['p1']);
        expect(
          bloc.state.videoUrl,
          contains('19ISG3-0pdfoZ48wZK3bLxwquRM6dfFTk'),
        );
        await bloc.close();
      },
    );

    test('call 2 plays videos[1], call 3 videos[2]', () async {
      for (final index in [1, 2]) {
        final bloc = VideoCallBloc(
          repository: _Repo(),
          partnerId: 'p1',
          videoIndex: index,
        )..add(const VideoCallStarted());
        await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.ready);
        expect(bloc.state.videoUrl, contains('id=second'));
        await bloc.close();
      }
    });

    test('a missing index is a failure, not another video', () async {
      final bloc = VideoCallBloc(
        repository: _Repo(),
        partnerId: 'p1',
        videoIndex: 5,
      )..add(const VideoCallStarted());
      await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.failure);
      await bloc.close();
    });

    test('reports the watched video once, with the exact API URL', () async {
      final repo = _Repo();
      final bloc = VideoCallBloc(repository: repo, partnerId: 'p1')
        ..add(const VideoCallStarted());
      await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.ready);
      expect(repo.watched, isEmpty, reason: 'only once playback starts');

      bloc
        ..add(const VideoCallVideoPlaying())
        ..add(const VideoCallVideoPlaying());
      await Future<void>.delayed(Duration.zero);
      // Raw URL from the GET response, not the converted playable one.
      expect(repo.watched, [('p1', _drive1)]);
      expect(bloc.state.status, VideoCallStatus.ready);
      await bloc.close();
    });

    test('a failing watched report is ignored', () async {
      final repo = _Repo(watchedFails: true);
      final bloc = VideoCallBloc(repository: repo, partnerId: 'p1')
        ..add(const VideoCallStarted());
      await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.ready);
      bloc.add(const VideoCallVideoPlaying());
      await Future<void>.delayed(Duration.zero);
      expect(repo.watched.length, 1);
      expect(bloc.state.status, VideoCallStatus.ready);
      expect(bloc.state.errorMessage, isNull);
      await bloc.close();
    });

    test('no watched report without a video', () async {
      final repo = _Repo(fail: true);
      final bloc = VideoCallBloc(repository: repo, partnerId: 'p1')
        ..add(const VideoCallStarted());
      await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.failure);
      bloc.add(const VideoCallVideoPlaying());
      await Future<void>.delayed(Duration.zero);
      expect(repo.watched, isEmpty);
      await bloc.close();
    });

    test('API error becomes a failure state', () async {
      final bloc = VideoCallBloc(repository: _Repo(fail: true), partnerId: 'x')
        ..add(const VideoCallStarted());
      await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.failure);
      expect(bloc.state.errorMessage, 'Partner not found.');
      await bloc.close();
    });
  });

  group('Video call screen', () {
    late _Mic mic;
    late _CallBloc callBloc;

    Future<_Permissions> pumpScreen(
      WidgetTester tester, {
      bool apiFails = false,
      PermissionResult permission = PermissionResult.granted,
    }) async {
      mic = _Mic();
      callBloc = _CallBloc();
      addTearDown(callBloc.close);
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(780, 1688);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final permissions = _Permissions(permission);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<DiscoverRepository>.value(
              value: _Repo(fail: apiFails),
            ),
            RepositoryProvider.value(
              value: PermissionRepository(service: permissions, prefs: prefs),
            ),
            // No real video player in widget tests.
            RepositoryProvider.value(
              value: const StartupPopups(profileVideo: false),
            ),
          ],
          child: BlocProvider<IncomingCallBloc>.value(
            value: callBloc,
            child: MaterialApp(
              home: VideoCallScreen(
                profile: const ProfileModel(id: 'p1', name: 'Aanya'),
                microphone: mic,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return permissions;
    }

    testWidgets('shows partner, timer, self view and all controls', (
      tester,
    ) async {
      final permissions = await pumpScreen(tester);
      expect(find.text('Aanya'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('video-call-self-preview')),
        findsOneWidget,
      );
      for (final key in [
        'call-speaker',
        'call-flip',
        'call-mute',
        'call-end',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      expect(permissions.requested, [
        AppPermission.camera,
        AppPermission.microphone,
      ]);

      // Timer counts 00:01, 00:02 ...
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:01'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:02'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('End hangs up at once; back is still blocked', (tester) async {
      await pumpScreen(tester);
      final popped = await tester.binding.handlePopRoute();
      await tester.pump();
      expect(popped, isTrue); // back is handled (blocked)
      expect(find.byKey(const ValueKey('video-call')), findsOneWidget);
      expect(callBloc.sent, isEmpty);

      // The Accept tap carrying over is ignored at first...
      await tester.tap(find.byKey(const ValueKey('call-end')));
      await tester.pump();
      expect(callBloc.sent, isEmpty);
      // ...after that, End hangs up immediately, long before 30 s.
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('call-end')));
      await tester.pump();
      // The duration shown (00:01) goes to the call log before End.
      expect(find.text('00:01'), findsOneWidget);
      expect(callBloc.sent, [
        const IncomingCallDurationShown(1),
        const IncomingCallHungUp(),
      ]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('mute really closes the microphone, unmute reopens it', (
      tester,
    ) async {
      await pumpScreen(tester);
      // Mic allowed: the call starts unmuted with the microphone open.
      expect(mic.open, isTrue);
      expect(find.text('Mute'), findsOneWidget);
      expect(find.byKey(const ValueKey('self-mic-on')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('call-mute')));
      await tester.pump();
      expect(mic.open, isFalse);
      expect(find.text('Unmute'), findsOneWidget);
      expect(find.byKey(const ValueKey('self-mic-off')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('call-mute')));
      await tester.pump();
      expect(mic.open, isTrue);
      expect(mic.starts, 2);
      expect(find.text('Mute'), findsOneWidget);

      // Leaving the call releases the microphone.
      await tester.pumpWidget(const SizedBox());
      expect(mic.open, isFalse);
    });

    testWidgets('speaker toggles on and off', (tester) async {
      await pumpScreen(tester);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('call-speaker')));
      await tester.pump();
      expect(find.byIcon(Icons.volume_down_rounded), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('call-speaker')));
      await tester.pump();
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('API error and denied camera are handled gracefully', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        apiFails: true,
        permission: PermissionResult.permanentlyDenied,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text("Partner's video is unavailable"), findsOneWidget);
      expect(find.text('Camera off'), findsOneWidget);
      // Without the microphone the call starts muted, mic closed.
      expect(find.text('Unmute'), findsOneWidget);
      expect(mic.open, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Partner video API (video.url)', () {
    String driveLink(String id) =>
        'https://drive.google.com/file/d/$id/view?usp=drivesdk';

    test('parses video.url and converts the Drive link', () {
      final r = PartnerVideosResponse.fromJson({
        '_id': '6b051720a391c23dc96bfa18',
        'video': {'url': driveLink('19ISG3-0pdfoZ48wZK3bLxwquRM6dfFTk')},
      });
      expect(r.id, '6b051720a391c23dc96bfa18');
      for (final index in [0, 1, 2]) {
        expect(
          r.callVideoUrl(index),
          'https://drive.usercontent.google.com/download?id=19ISG3-0pdfoZ48wZK3bLxwquRM6dfFTk&export=download&confirm=t',
        );
      }
    });

    test('missing or invalid video.url gives no URL', () {
      for (final body in <Object?>[
        {'_id': 'a'},
        {'_id': 'a', 'video': null},
        {'_id': 'a', 'video': {}},
        {
          '_id': 'a',
          'video': {'url': ''},
        },
        {
          '_id': 'a',
          'video': {'url': 'not a url'},
        },
      ]) {
        expect(
          PartnerVideosResponse.fromJson(body).callVideoUrl(0),
          isNull,
          reason: '$body',
        );
      }
    });

    test('each accepted partner gets its own video', () async {
      final repo = _PerPartnerRepo({
        'pA': {
          '_id': 'pA',
          'video': {'url': driveLink('videoA')},
        },
        'pB': {
          '_id': 'pB',
          'video': {'url': driveLink('videoB')},
        },
        'pC': {
          '_id': 'pC',
          'video': {'url': driveLink('videoC')},
        },
      });
      for (final (partner, index) in [('pA', 0), ('pB', 1), ('pC', 2)]) {
        final bloc = VideoCallBloc(
          repository: repo,
          partnerId: partner,
          videoIndex: index,
        )..add(const VideoCallStarted());
        await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.ready);
        expect(bloc.state.videoUrl, contains('id=video${partner[1]}'));
        await bloc.close();
      }
      expect(repo.asked, ['pA', 'pB', 'pC']);
    });

    test("another partner's response is never played", () async {
      final bloc = VideoCallBloc(
        repository: _PerPartnerRepo({
          'pA': {
            '_id': 'pB',
            'video': {'url': driveLink('videoB')},
          },
        }),
        partnerId: 'pA',
      )..add(const VideoCallStarted());
      await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.failure);
      expect(bloc.state.videoUrl, isNull);
      await bloc.close();
    });

    test('a partner without a video is a failure state', () async {
      final bloc = VideoCallBloc(
        repository: _PerPartnerRepo({
          'pA': {'_id': 'pA'},
        }),
        partnerId: 'pA',
      )..add(const VideoCallStarted());
      await bloc.stream.firstWhere((s) => s.status == VideoCallStatus.failure);
      await bloc.close();
    });
  });
}
