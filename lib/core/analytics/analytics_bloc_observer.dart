import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/call/bloc/call_bloc.dart';
import '../../features/chat_details/bloc/chat_details_bloc.dart';
import '../../features/dashboard/bloc/dashboard_bloc.dart';
import '../../features/home/bloc/home_bloc.dart';
import '../../features/home/view/home_screen.dart' show HomeTab;
import '../../features/login/bloc/login_bloc.dart';
import '../../features/otp/bloc/otp_bloc.dart';
import '../../features/outgoing_call/bloc/outgoing_call_bloc.dart';
import '../../features/profile/bloc/profile_bloc.dart';
import '../crash/crash_reporter.dart';
import 'analytics_service.dart';

/// Turns bloc activity into analytics without touching any bloc.
///
/// * [onEvent]: every public user-driven event becomes a `user_action`
///   (only the event's class name is sent, never its payload).
/// * [onChange]: state transitions that mean something to the business
///   (login, logout, calls, chat messages, availability) become their own
///   events.
class AnalyticsBlocObserver extends BlocObserver {
  AnalyticsBlocObserver([AnalyticsService? service])
    : _a = service ?? AnalyticsService.instance;

  final AnalyticsService _a;

  /// Events that are not user actions: loads, typing, timers.
  static final RegExp _ignoredEvent = RegExp(
    r'^_|Started$|Changed$|Ticked$|StatusRefreshed$',
  );

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    try {
      final name = event.runtimeType.toString();

      // Incoming chat message (private event class, so matched by name).
      if (name == '_ChatMessageReceived') {
        final mine = (event as dynamic).message.isMine as bool;
        if (!mine) _a.logChatMessage(sent: false);
        return;
      }
      if (event is HomeTabSelected) {
        final i = event.index.clamp(0, HomeTab.values.length - 1);
        _a.logTabSelected(HomeTab.values[i].name);
        return;
      }
      if (_ignoredEvent.hasMatch(name)) return;
      _a.logAction(
        name,
        params: {
          'source': AnalyticsService.slug(
            bloc.runtimeType.toString().replaceAll('Bloc', ''),
          ),
        },
      );
    } catch (_) {
      // Analytics must never break the app.
    }
  }

  /// Bloc rethrows after this hook, so the error reaches Crashlytics through
  /// the global handlers; here it only leaves a breadcrumb.
  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    CrashReporter.instance.log(
      'bloc error in ${bloc.runtimeType}: ${error.runtimeType}',
    );
    super.onError(bloc, error, stackTrace);
  }

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    try {
      final from = change.currentState;
      final to = change.nextState;

      if (from is LoginState && to is LoginState) {
        if (from.status != LoginStatus.success &&
            to.status == LoginStatus.success) {
          _a.logEvent(AnalyticsEvents.loginOtpRequested);
        }
      } else if (from is OtpState && to is OtpState) {
        if (from.status != OtpStatus.verified &&
            to.status == OtpStatus.verified) {
          _a.logLogin();
        }
      } else if (from is ProfileState && to is ProfileState) {
        if (!from.loggedOut && to.loggedOut) _a.logLogout();
      } else if (from is DashboardState && to is DashboardState) {
        if (to.toggleCount != from.toggleCount) {
          _a.logEvent(AnalyticsEvents.availabilityToggled, {
            'is_online': to.isOnline,
          });
        }
      } else if (from is ChatDetailsState && to is ChatDetailsState) {
        if (to.sentCount > from.sentCount) _a.logChatMessage(sent: true);
      } else if (from is CallState && to is CallState) {
        _incomingCall(from, to);
      } else if (from is OutgoingCallState && to is OutgoingCallState) {
        _outgoingCall(from, to);
      }
    } catch (_) {
      // Analytics must never break the app.
    }
  }

  void _incomingCall(CallState from, CallState to) {
    if (from.phase == to.phase) return;
    const d = 'incoming';
    switch (to.phase) {
      case CallPhase.ringing:
        _a.logCall(AnalyticsEvents.callReceived, d);
      case CallPhase.connecting:
        _a.logCall(AnalyticsEvents.callStarted, d);
      case CallPhase.active:
        _a.logCall(AnalyticsEvents.callConnected, d);
      case CallPhase.idle:
        _a.logCall(
          AnalyticsEvents.callEnded,
          d,
          durationSeconds: from.elapsedSeconds,
          result: from.phase == CallPhase.ringing
              ? 'not_answered'
              : 'completed',
        );
    }
  }

  void _outgoingCall(OutgoingCallState from, OutgoingCallState to) {
    if (from.phase == to.phase) return;
    const d = 'outgoing';
    switch (to.phase) {
      case OutgoingCallPhase.starting:
        _a.logCall(AnalyticsEvents.callStarted, d);
      case OutgoingCallPhase.connecting:
        _a.logCall(AnalyticsEvents.callConnected, d);
      case OutgoingCallPhase.ended:
        _a.logCall(
          AnalyticsEvents.callEnded,
          d,
          durationSeconds: to.elapsedSeconds,
          result: to.unanswered
              ? 'unanswered'
              : (from.phase == OutgoingCallPhase.active
                    ? 'completed'
                    : 'failed'),
        );
      case OutgoingCallPhase.idle ||
          OutgoingCallPhase.ringing ||
          OutgoingCallPhase.active:
        break;
    }
  }
}
