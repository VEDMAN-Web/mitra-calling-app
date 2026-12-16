import '../../data/models/call_token.dart';
import '../network/chat_log.dart';
import 'real_call_engine.dart';

/// The Agora connection behind a partner's video: [start] when the video call
/// screen opens, [stop] when it closes. A failure only means there is no
/// connection; the video is not affected.
class BackgroundCallSession {
  BackgroundCallSession({
    required BackgroundCallEngine? engine,
    required Future<CallToken> Function(String partnerId) fetchToken,
    required String? Function() userId,
  }) : _engine = engine,
       _fetchToken = fetchToken,
       _userId = userId;

  /// Null when the app's engine cannot hold one (tests): nothing happens.
  final BackgroundCallEngine? _engine;
  final Future<CallToken> Function(String partnerId) _fetchToken;
  final String? Function() _userId;

  /// The partner being connected or connected; null when none.
  String? _partnerId;

  /// Bumped by [start] and [stop], so a late token is dropped.
  int _request = 0;

  Future<void> start(String partnerId) async {
    final engine = _engine;
    if (engine == null || _partnerId == partnerId) return;
    _partnerId = partnerId;
    final request = ++_request;
    try {
      ChatLog.fakeCall(
        '🔵 AGORA BACKGROUND: Requesting token for partner',
        partnerId: partnerId,
      );
      final token = await _fetchToken(partnerId);
      ChatLog.fakeCall(
        '🔵 AGORA BACKGROUND: Token received - channel=${token.channel} uid=${token.uid ?? agoraUidFromId(_userId() ?? '')}',
        partnerId: partnerId,
        channel: token.channel,
      );
      if (request != _request) {
        ChatLog.fakeCall(
          '🔵 AGORA BACKGROUND: Join cancelled (newer request started)',
          partnerId: partnerId,
        );
        return;
      }
      ChatLog.fakeCall(
        '🔵 AGORA BACKGROUND: Joining channel (full Agora connection starting)...',
        partnerId: partnerId,
        channel: token.channel,
      );
      await engine.joinBackground(
        channel: token.channel,
        token: token.token,
        uid: token.uid ?? agoraUidFromId(_userId() ?? ''),
        partnerId: partnerId,
      );
      ChatLog.fakeCall(
        '🟢 AGORA BACKGROUND: Successfully joined channel - CONNECTION ACTIVE',
        partnerId: partnerId,
        channel: token.channel,
      );
    } catch (e, stack) {
      ChatLog.fakeCall(
        '🔴 AGORA BACKGROUND: Connection FAILED - $e',
        partnerId: partnerId,
      );
      ChatLog.failure('background Agora connection failed', e, stack);
      if (request == _request) await engine.leaveBackground();
    }
  }

  Future<void> stop() async {
    if (_partnerId == null) return;
    final partnerId = _partnerId;
    _partnerId = null;
    _request++;
    ChatLog.fakeCall(
      '🟡 AGORA BACKGROUND: Leaving channel - CONNECTION CLOSING',
      partnerId: partnerId ?? 'unknown',
    );
    await _engine?.leaveBackground();
  }
}
