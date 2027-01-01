import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/models/favorite_toast.dart';
import '../../features/chat_details/bloc/chat_details_bloc.dart';
import '../../features/delete_account/bloc/delete_account_bloc.dart';
import '../../features/discover/bloc/discover_bloc.dart';
import '../../features/discover/bloc/discover_video_call_bloc.dart';
import '../../features/edit_profile/bloc/edit_profile_bloc.dart';
import '../../features/email_login/bloc/email_login_bloc.dart';
import '../../features/email_otp/bloc/email_otp_bloc.dart';
import '../../features/home/bloc/home_bloc.dart';
import '../../features/login/bloc/login_bloc.dart';
import '../../features/logout/bloc/logout_bloc.dart';
import '../../features/partner_safety/bloc/block_partner_bloc.dart';
import '../../features/partner_safety/bloc/report_partner_bloc.dart';
import '../../features/profile_details/bloc/profile_details_bloc.dart';
import '../../features/real_call/bloc/real_call_bloc.dart';
import '../../features/reels/bloc/reels_bloc.dart';
import '../../features/wallet/bloc/diamond_bloc.dart';
import '../crash/crash_reporter.dart';
import '../facebook/facebook_bloc_tracker.dart';
import '../notifications/onesignal_push_service.dart';
import 'analytics_service.dart';

/// Central, read-only tap on every Bloc: turns user intents (events) and
/// their outcomes (state changes) into analytics, so no Bloc / screen
/// business code needs to change. Event payloads (message text, e-mail, OTP,
/// ...) are never read.
class AnalyticsBlocObserver extends BlocObserver {
  AnalyticsBlocObserver([AnalyticsService? service])
    : _a = service ?? AnalyticsService.instance;

  final AnalyticsService _a;
  final FacebookBlocTracker _fb = FacebookBlocTracker();

  static const tabNames = [
    'discover',
    'reels',
    'chats',
    'diamonds',
    'me',
  ];

  /// Unhandled exceptions inside any Bloc: reported as non-fatal, with the
  /// full stack trace.
  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    CrashReporter.recordError(
      error,
      stackTrace,
      reason: 'bloc_error: ${bloc.runtimeType}',
    );
  }

  // ---- user intents -------------------------------------------------------

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    try {
      _onEvent(event);
    } catch (_) {}
    try {
      _fb.onEvent(event);
    } catch (_) {}
  }

  void _onEvent(Object? e) {
    switch (e) {
      case HomeTabChanged():
        if (e.index < 0 || e.index >= tabNames.length) return;
        final tab = tabNames[e.index];
        _a.homeScreen = 'home_$tab';
        _a.tabSelected(tab);
        _a.logScreenView(_a.homeScreen);
      case QuickLoginPressed():
        _a.logEvent(AnalyticsEvents.loginStarted, {'method': 'guest'});
      case MoreOptionsPressed():
        _a.buttonTap('more_login_options');
      case SendOtpPressed():
        _a.logEvent(AnalyticsEvents.loginStarted, {'method': 'email'});
      case ResendPressed():
        _a.buttonTap('resend_otp');
      case VerifyPressed():
        _a.buttonTap('verify_otp');
      case LogoutRequested():
        _a.buttonTap('logout');
      case DeleteAccountRequested():
        _a.buttonTap('delete_account');
      case EditProfileSubmitted():
        _a.buttonTap('save_profile');
      case EditProfilePhotoPressed():
        _a.buttonTap('change_profile_photo');
      case BlockPartnerRequested():
        _a.buttonTap('block_partner');
      case ReportSubmitted():
        _a.buttonTap('report_partner');
      case FavoriteToggled():
        _a.buttonTap('favorite_toggle', extra: {'source': 'discover'});
      case ProfileFavoriteToggled():
        _a.buttonTap('favorite_toggle', extra: {'source': 'profile_details'});
      case DiscoverVideoCallRequested():
        _a.logEvent(AnalyticsEvents.callRequested, {'source': 'discover'});
      case DiscoverRecordedCallAccepted():
        _a.buttonTap('incoming_call_accept');
      case DiscoverVideoCallPlaybackStarted():
        _a.logEvent(AnalyticsEvents.callStarted, {'call_type': 'direct_video'});
      case DiscoverVideoCallEnded():
        _a.logEvent(AnalyticsEvents.callCompleted, {
          'call_type': 'direct_video',
        });
      case RealCallAcceptPressed():
        _a.buttonTap('call_accept');
      case RealCallDeclinePressed():
        _a.logEvent(AnalyticsEvents.callDeclined);
      case RealCallEndPressed():
        _a.buttonTap('call_end');
      case RealCallMuteToggled():
        _a.buttonTap('call_mute_toggle');
      case RealCallCameraFlipped():
        _a.buttonTap('call_camera_flip');
      case ChatDetailsLoaded():
        _a.logEvent(AnalyticsEvents.chatOpened);
      case ChatDetailsMessageSent():
        // Only that a message was sent: never its text.
        _a.logEvent(AnalyticsEvents.chatMessageSent);
      case ChatDetailsImageSent():
        _a.logEvent(AnalyticsEvents.chatImageSent);
      case ChatDetailsMessageReceived():
        _a.logEvent(AnalyticsEvents.chatMessageReceived);
      case DiamondPackSelected():
        _a.buttonTap('diamond_pack_select');
      case DiamondPurchaseRequested():
        _a.logEvent(AnalyticsEvents.purchaseStarted);
      default:
        break;
    }
  }

  // ---- outcomes -----------------------------------------------------------

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    try {
      _onChange(change.currentState, change.nextState);
    } catch (_) {}
    try {
      _fb.onChange(change.currentState, change.nextState);
      // Discover / Reels favorites (Profile Details is handled by the tracker).
      final from = change.currentState, to = change.nextState;
      if (from is DiscoverState && to is DiscoverState) {
        _fb.favorite(from.toast, to.toast, 'discover');
      } else if (from is ReelsState && to is ReelsState) {
        _fb.favorite(from.toast, to.toast, 'reels');
      }
    } catch (_) {}
  }

  void _onChange(Object? from, Object? to) {
    switch ((from, to)) {
      case (LoginState(), LoginState()):
        final f = from as LoginState, t = to as LoginState;
        if (f.status != t.status) {
          if (t.status == LoginStatus.success) {
            _a.logEvent(AnalyticsEvents.loginSuccess, {'method': 'guest'});
          } else if (t.status == LoginStatus.failure) {
            _a.logEvent(AnalyticsEvents.loginFailed, {'method': 'guest'});
          }
        }
      case (EmailOtpState(), EmailOtpState()):
        final f = from as EmailOtpState, t = to as EmailOtpState;
        if (f.status != t.status) {
          if (t.status == EmailOtpStatus.success) {
            _a.logEvent(AnalyticsEvents.loginSuccess, {'method': 'email'});
          } else if (t.status == EmailOtpStatus.failure &&
              f.status == EmailOtpStatus.verifying) {
            _a.logEvent(AnalyticsEvents.loginFailed, {'method': 'email'});
          }
        }
      case (LogoutState(), LogoutState()):
        final f = from as LogoutState, t = to as LogoutState;
        if (f.status != t.status && t.status == LogoutStatus.success) {
          _a.logEvent(AnalyticsEvents.logout);
          _a.clearUser();
          OneSignalPushService.instance.logout();
        }
      case (DeleteAccountState(), DeleteAccountState()):
        final f = from as DeleteAccountState, t = to as DeleteAccountState;
        if (f.status != t.status && t.status == DeleteAccountStatus.success) {
          _a.logEvent(AnalyticsEvents.accountDeleted);
          _a.clearUser();
          OneSignalPushService.instance.logout();
        }
      case (DiscoverState(), DiscoverState()):
        _favoriteOutcome(
          (from as DiscoverState).toast,
          (to as DiscoverState).toast,
          'discover',
        );
      case (ProfileDetailsState(), ProfileDetailsState()):
        _favoriteOutcome(
          (from as ProfileDetailsState).toast,
          (to as ProfileDetailsState).toast,
          'profile_details',
        );
      case (ReelsState(), ReelsState()):
        _favoriteOutcome(
          (from as ReelsState).toast,
          (to as ReelsState).toast,
          'reels',
        );
      case (RealCallState(), RealCallState()):
        _callOutcome(from as RealCallState, to as RealCallState);
      case (DiamondState(), DiamondState()):
        final f = from as DiamondState, t = to as DiamondState;
        if (t.notice != null &&
            t.notice?.id != f.notice?.id &&
            !t.notice!.isPending) {
          _a.logEvent(
            t.notice!.isError
                ? AnalyticsEvents.purchaseFailed
                : AnalyticsEvents.purchaseCompleted,
          );
        }
      default:
        break;
    }
  }

  void _favoriteOutcome(FavoriteToast? from, FavoriteToast? to, String source) {
    if (to == null || to.id == from?.id) return;
    switch (to.type) {
      case FavoriteToastType.added:
        _a.logEvent(AnalyticsEvents.favoriteAdded, {'source': source});
      case FavoriteToastType.removed:
        _a.logEvent(AnalyticsEvents.favoriteRemoved, {'source': source});
      default:
        break;
    }
  }

  void _callOutcome(RealCallState from, RealCallState to) {
    if (from.status != to.status) {
      if (to.status == RealCallStatus.incoming) {
        _a.logEvent(AnalyticsEvents.callIncoming);
      } else if (to.status == RealCallStatus.active) {
        _a.logEvent(AnalyticsEvents.callStarted);
      }
    }
    // The call screen closed: it was on, now it is not.
    if (from.profile != null && to.profile == null) {
      _a.logEvent(AnalyticsEvents.callCompleted, {
        'duration_sec': from.seconds,
        'was_connected': from.status == RealCallStatus.active,
      });
    }
  }
}
