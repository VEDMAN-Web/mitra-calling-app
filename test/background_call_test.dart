import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/background_call_session.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/call_token.dart';

const _userId = '6b0e9809f4645b4a7d3ae166';

class _Engine implements BackgroundCallEngine {
  final List<String> log = [];
  bool fails = false;

  @override
  Future<void> joinBackground({
    required String channel,
    required String token,
    required int uid,
    String partnerId = '',
  }) async {
    log.add('join $channel $token $uid');
    if (fails) throw StateError('join failed');
  }

  @override
  Future<void> leaveBackground() async => log.add('leave');
}

void main() {
  late _Engine engine;
  late List<String> requests;
  late Future<CallToken> Function(String) answer;
  late BackgroundCallSession session;

  const token = CallToken(channel: 'c1', token: 't1');
  final joined = 'join c1 t1 ${agoraUidFromId(_userId)}';

  setUp(() {
    engine = _Engine();
    requests = [];
    answer = (_) async => token;
    session = BackgroundCallSession(
      engine: engine,
      fetchToken: (id) {
        requests.add(id);
        return answer(id);
      },
      userId: () => _userId,
    );
  });

  test('joins once however often it starts, and leaves once', () async {
    await Future.wait([session.start('p1'), session.start('p1')]);
    expect(requests, ['p1']);
    expect(engine.log, [joined]);
    await session.stop();
    await session.stop();
    expect(engine.log, [joined, 'leave']);
  });

  test('a later video connects again', () async {
    await session.start('p1');
    await session.stop();
    await session.start('p1');
    expect(engine.log, [joined, 'leave', joined]);
  });

  test('ended before the token arrives: never joins', () async {
    final gate = Completer<CallToken>();
    answer = (_) => gate.future;
    final starting = session.start('p1');
    await session.stop();
    gate.complete(token);
    await starting;
    expect(engine.log, ['leave']);
  });

  test('a failing token request joins nothing and does not throw', () async {
    answer = (_) async => throw const ApiException('Not found.');
    await session.start('p1');
    expect(engine.log, ['leave']);
  });

  test('a failing join is left', () async {
    engine.fails = true;
    await session.start('p1');
    expect(engine.log, [joined, 'leave']);
  });

  test('token response: both namings, optional uid, rejects the rest', () {
    final other = CallToken.fromJson({
      'channelName': 'c',
      'rtcToken': 't',
      'uid': 7,
    });
    expect((other.channel, other.token, other.uid), ('c', 't', 7));
    expect(CallToken.fromJson({'channel': 'c', 'token': 't'}).uid, isNull);
    expect(
      () => CallToken.fromJson({'channel': 'c'}),
      throwsA(isA<ApiException>()),
    );
  });
}
