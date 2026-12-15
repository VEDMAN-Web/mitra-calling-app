import 'package:flutter/foundation.dart';

import '../crash/crash_reporter.dart';
import 'api_exception.dart';

/// Debug-only chat logs with fixed prefixes. Tokens are never logged.
class ChatLog {
  ChatLog._();

  static const socket = 'CHAT_SOCKET';
  static const connect = 'CHAT_CONNECT';
  static const joinRoom = 'CHAT_JOIN_ROOM';
  static const open = 'CHAT_OPEN';
  static const send = 'CHAT_SEND_MESSAGE';
  static const receive = 'CHAT_RECEIVE_MESSAGE';
  static const error = 'CHAT_ERROR';

  /// Real (Agora) video-call debug logs: searchable with this one prefix
  /// end to end (call:start -> token -> engine join -> remote join/leave).
  static const agora = 'AGORA_USER';

  static void log(String tag, String message) {
    if (kDebugMode) debugPrint('[$tag] $message');
  }

  /// One step of a fake / fallback video call, debug builds only:
  /// `[FAKE_CALL] <time> partnerId=.. channelName=.. <event>`. Never pass a
  /// token.
  static void fakeCall(String event, {String? partnerId, String? channel}) =>
      log(
        'FAKE_CALL',
        '${DateTime.now().toIso8601String()} '
        'partnerId=${partnerId ?? '-'} channelName=${channel ?? '-'} $event',
      );

  /// The real failure behind a user-facing message: exception and stack.
  static void failure(String where, Object e, [StackTrace? stack]) {
    // Unexpected failures (not plain API / network errors) go to Crashlytics.
    if (e is! ApiException) {
      CrashReporter.recordError(e, stack, reason: 'chat: $where');
    }
    if (!kDebugMode) return;
    debugPrint('[$error] $where: ${e.runtimeType}: $e');
    if (e is Error && stack == null) stack = e.stackTrace;
    if (stack != null) debugPrint('[$error] $stack');
  }
}
