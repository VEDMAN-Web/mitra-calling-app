import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/models/partner_profile.dart';
import '../../features/application_status/bloc/application_status_bloc.dart';
import '../../features/call/bloc/call_bloc.dart';
import '../../features/chat_details/bloc/chat_details_bloc.dart';
import '../../features/create_profile/bloc/create_profile_bloc.dart';
import '../../features/dashboard/bloc/dashboard_bloc.dart';
import '../../features/home/bloc/home_bloc.dart';
import '../../features/home/view/home_screen.dart' show HomeTab;
import '../../features/login/bloc/login_bloc.dart';
import '../../features/otp/bloc/otp_bloc.dart';
import '../../features/outgoing_call/bloc/outgoing_call_bloc.dart';
import '../../features/payout_account/bloc/payout_account_bloc.dart';
import '../../features/profile/bloc/profile_bloc.dart';
import '../../features/safety/bloc/blocked_users_bloc.dart';
import '../../features/safety/bloc/user_safety_bloc.dart';
import '../../features/selfie_verification/bloc/selfie_bloc.dart';
import '../../features/upload_id/bloc/upload_id_bloc.dart';
import '../../features/wallet/bloc/wallet_bloc.dart';
import '../crash/crash_reporter.dart';
import '../facebook/facebook_bloc_tracker.dart';
import '../facebook/facebook_events.dart';
import '../router/app_router.dart';
import 'analytics_service.dart';

/// Turns bloc activity into Firebase Analytics + Meta App Events without
/// touching any bloc.
///
/// * [onEvent]: public user-driven events become `user_action` plus dedicated
///   intent events (accept/reject call, emoji, wallet tab, unblock, etc.).
/// * [onChange]: confirmed state transitions become Firebase Analytics and
///   Facebook business events.
class AnalyticsBlocObserver extends BlocObserver {
  AnalyticsBlocObserver([AnalyticsService? service, FacebookBlocTracker? fb])
    : _a = service ?? AnalyticsService.instance,
      _fb = fb ?? FacebookBlocTracker();

  final AnalyticsService _a;
  final FacebookBlocTracker _fb;
  bool _pendingAccountDeletion = false;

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
        if (!mine) {
          _a.logChatMessage(sent: false);
          FacebookEvents.instance.messageReceived();
        }
        return;
      }
      _fb.onEvent(event);
      _trackFirebaseIntent(event);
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
    CrashReporter.instance.recordNonFatal(
      error,
      stackTrace,
      reason: 'bloc_${bloc.runtimeType}',
    );
    super.onError(bloc, error, stackTrace);
  }

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    try {
      final from = change.currentState;
      final to = change.nextState;

      switch ((from, to)) {
        case (LoginState f, LoginState t) when f.status != t.status:
          if (t.status == LoginStatus.success) {
            _a.logEvent(AnalyticsEvents.loginOtpRequested);
          } else if (t.status == LoginStatus.failure) {
            _a.logLoginFailed();
          }
        case (OtpState f, OtpState t) when f.status != t.status:
          if (t.status == OtpStatus.verified) {
            _a.logEvent(AnalyticsEvents.otpVerified, {'method': 'email_otp'});
            _a.logLogin();
            if (t.nextRoute != null && t.nextRoute != AppRoutes.home) {
              _a.logSignUp();
            }
          } else if (t.status == OtpStatus.failure &&
              f.status == OtpStatus.verifying) {
            _a.logLoginFailed();
          }
        case (CreateProfileState f, CreateProfileState t)
            when f.status != t.status:
          if (t.status == CreateProfileStatus.saved) {
            if (t.isEditing) {
              _a.logEvent(AnalyticsEvents.profileUpdated);
            } else {
              _a.logEvent(AnalyticsEvents.profileCompleted);
              _a.logSignUp(method: 'partner_profile');
            }
          }
        case (UploadIdState f, UploadIdState t) when f.status != t.status:
          if (t.status == UploadIdStatus.submitted) {
            _a.logEvent(AnalyticsEvents.idDocumentSubmitted, {
              'document_type': t.selected.name,
            });
          }
        case (SelfieState f, SelfieState t) when f.status != t.status:
          if (t.status == SelfieStatus.submitted) {
            _a.logEvent(AnalyticsEvents.selfieVerificationSubmitted);
          } else if (t.status == SelfieStatus.failure) {
            _a.logEvent(AnalyticsEvents.selfieVerificationFailed);
          }
        case (ApplicationStatusState f, ApplicationStatusState t)
            when f.isLoading && !t.isLoading && t.error == null:
          if (t.status == VerificationStatus.approved) {
            _a.logEvent(AnalyticsEvents.partnerApproved);
          } else {
            _a.logEvent(AnalyticsEvents.applicationStatusChecked, {
              'verification_status': t.status.name,
            });
          }
        case (DashboardState f, DashboardState t):
          if (t.profile != null && f.profile?.id != t.profile?.id) {
            _a.setUserId(t.profile!.id);
          }
          if (t.toggleCount != f.toggleCount) {
            CrashReporter.instance.setKey('is_online', t.isOnline);
            _a.logEvent(AnalyticsEvents.availabilityToggled, {
              'is_online': t.isOnline,
            });
          } else if (t.actionErrorId != f.actionErrorId &&
              t.actionError != null) {
            _a.logEvent(AnalyticsEvents.onlineToggleFailed);
          }
        case (ChatDetailsState f, ChatDetailsState t):
          if (t.sentCount > f.sentCount) {
            if (!f.messages.items.any((m) => m.isMine)) {
              _a.logEvent(AnalyticsEvents.chatStarted);
            }
            _a.logChatMessage(
              sent: true,
              type: f.isSendingImage ? 'image' : 'text',
            );
          }
        case (CallState f, CallState t):
          _incomingCall(f, t);
        case (OutgoingCallState f, OutgoingCallState t):
          _outgoingCall(f, t);
        case (WalletState f, WalletState t):
          if (f.isWithdrawing &&
              !t.isWithdrawing &&
              t.noticeId != f.noticeId) {
            if (t.isError) {
              _a.logEvent(AnalyticsEvents.withdrawalFailed);
            } else {
              final paise = t.withdrawals.items.firstOrNull?.amountPaise ?? 0;
              _a.logWithdrawalRequested(amountInr: paise / 100.0);
            }
          }
        case (PayoutAccountState f, PayoutAccountState t)
            when f.status != t.status:
          if (t.status == PayoutAccountStatus.saved) {
            _a.logEvent(AnalyticsEvents.payoutAccountSaved, {
              'payout_method': t.input.method.name,
            });
          } else if (t.status == PayoutAccountStatus.failure) {
            _a.logEvent(AnalyticsEvents.payoutAccountFailed, {
              'payout_method': t.input.method.name,
            });
          }
        case (ProfileState f, ProfileState t):
          if (!f.loggedOut && t.loggedOut) {
            if (_pendingAccountDeletion) {
              _pendingAccountDeletion = false;
              _a.logEvent(AnalyticsEvents.accountDeletionCompleted);
            } else {
              _a.logLogout();
            }
          }
          if (t.uploadDone > f.uploadDone) {
            _a.logEvent(AnalyticsEvents.mediaUploaded, {
              'media_type': f.isUploadingReel ? 'reel' : 'post',
            });
          } else if (f.uploadError != t.uploadError && t.uploadError != null) {
            _a.logEvent(AnalyticsEvents.mediaUploadFailed, {
              'media_type': f.isUploadingReel ? 'reel' : 'post',
            });
          }
        case (UserSafetyState f, UserSafetyState t) when f.status != t.status:
          if (t.status == UserSafetyStatus.reported) {
            _a.logEvent(AnalyticsEvents.userReported);
          } else if (t.status == UserSafetyStatus.blocked) {
            _a.logEvent(AnalyticsEvents.userBlocked);
          }
        default:
          break;
      }
      _fb.onChange(from, to);
    } catch (_) {
      // Analytics must never break the app.
    }
  }

  void _trackFirebaseIntent(Object? event) {
    switch (event) {
      case CreateProfileStarted():
        _a.logEvent(AnalyticsEvents.profileCreationStarted);
      case CallAcceptRequested():
        _a.logCall(AnalyticsEvents.callAccepted, 'incoming');
      case CallDeclineRequested():
        _a.logCall(AnalyticsEvents.callRejected, 'incoming');
      case CallEmojiSent():
        _a.logEvent(AnalyticsEvents.callEmojiSent, {
          'emoji_id': event.emoji.id,
          'call_direction': 'incoming',
        });
      case OutgoingCallEmojiSent():
        _a.logEvent(AnalyticsEvents.callEmojiSent, {
          'emoji_id': event.emoji.id,
          'call_direction': 'outgoing',
        });
      case ChatCallRequestAccepted():
        _a.logEvent(AnalyticsEvents.callRequestAccepted);
      case ChatCallRequestDeferred():
        _a.logEvent(AnalyticsEvents.callRequestDeferred);
      case WalletTabSelected():
        _a.logEvent(AnalyticsEvents.walletTabSelected, {'tab': event.tab.name});
      case ProfileDeleteAccountRequested():
        _pendingAccountDeletion = true;
        _a.logEvent(AnalyticsEvents.accountDeletionInitiated);
      case ProfileLogoutRequested():
        _pendingAccountDeletion = false;
      case BlockedUserUnblocked():
        _a.logEvent(AnalyticsEvents.userUnblocked);
      default:
        break;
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
        if (from.phase == CallPhase.ringing) {
          _a.logCall(AnalyticsEvents.callMissed, d, result: 'not_answered');
        } else {
          _a.logCall(
            AnalyticsEvents.callEnded,
            d,
            durationSeconds: from.elapsedSeconds,
            result: 'completed',
          );
        }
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
        if (to.unanswered) {
          _a.logCall(AnalyticsEvents.callRejected, d, result: 'unanswered');
        } else if (from.phase == OutgoingCallPhase.active) {
          _a.logCall(
            AnalyticsEvents.callEnded,
            d,
            durationSeconds: to.elapsedSeconds,
            result: 'completed',
          );
        } else {
          _a.logCall(AnalyticsEvents.callFailed, d, result: 'failed');
        }
      case OutgoingCallPhase.idle ||
          OutgoingCallPhase.ringing ||
          OutgoingCallPhase.active:
        break;
    }
  }
}
