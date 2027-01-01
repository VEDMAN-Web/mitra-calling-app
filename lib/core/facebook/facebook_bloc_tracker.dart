import '../../data/models/favorite_toast.dart';
import '../../data/models/permission_item.dart';
import '../../features/chat_details/bloc/chat_details_bloc.dart';
import '../../features/delete_account/bloc/delete_account_bloc.dart';
import '../../features/discover/bloc/discover_video_call_bloc.dart';
import '../../features/edit_profile/bloc/edit_profile_bloc.dart';
import '../../features/email_login/bloc/email_login_bloc.dart';
import '../../features/email_otp/bloc/email_otp_bloc.dart';
import '../../features/locale/bloc/locale_bloc.dart';
import '../../features/login/bloc/login_bloc.dart';
import '../../features/logout/bloc/logout_bloc.dart';
import '../../features/partner_safety/bloc/block_partner_bloc.dart';
import '../../features/partner_safety/bloc/report_partner_bloc.dart';
import '../../features/permissions/bloc/permissions_bloc.dart';
import '../../features/profile_details/bloc/profile_details_bloc.dart';
import '../../features/real_call/bloc/real_call_bloc.dart';
import '../../features/wallet/bloc/diamond_bloc.dart';
import '../../core/constants/app_strings.dart';
import 'facebook_events.dart';

/// Turns Bloc intents (events) and outcomes (state changes) into Meta App
/// Events. Called from `AnalyticsBlocObserver`, so no Bloc / screen needs to
/// change. Success events are derived from the state that proves the
/// operation succeeded; failures only from a real failure state.
class FacebookBlocTracker {
  FacebookBlocTracker([FacebookEvents? events])
    : _fb = events ?? FacebookEvents.instance;

  final FacebookEvents _fb;

  // ---- user intents -------------------------------------------------------

  void onEvent(Object? e) {
    switch (e) {
      case DiscoverVideoCallRequested():
        _fb.callButtonClicked(partnerId: e.profile.id);
      case RealCallRequested():
        _fb.callEvent(FbEvent.videoCallInitiated, partnerId: e.profile.id);
      case RealCallAcceptPressed():
        // Accepting an incoming call; success is `call_connected`.
        _fb.callEvent(FbEvent.callAccepted);
      case RealCallDeclinePressed():
        _fb.callEvent(FbEvent.callRejected);
      case DiscoverRecordedCallAccepted():
        _fb.callEvent(
          FbEvent.callAccepted,
          partnerId: e.profile.id,
          callType: 'recorded',
        );
      case DiscoverVideoCallPlaybackStarted():
        _fb.callEvent(FbEvent.callConnected, callType: 'recorded');
      case DiscoverVideoCallEnded():
        _fb.callEvent(FbEvent.callEnded, callType: 'recorded');
      case DiscoverVideoCallPlaybackFailed():
        _fb.callEvent(
          FbEvent.callFailed,
          callType: 'recorded',
          callStatus: 'playback_failed',
        );
      case DiamondPackSelected():
        _fb.diamondPackageSelected(packageId: e.packageId);
      case DeleteAccountRequested():
        _fb.accountDeletionInitiated();
      case PermissionToggled():
        _fb.permissionToggled(
          e.type.name,
          notifications: e.type == PermissionType.notifications,
        );
      default:
        break;
    }
  }

  // ---- outcomes -----------------------------------------------------------

  void onChange(Object? from, Object? to) {
    switch ((from, to)) {
      case (LoginState f, LoginState t) when f.status != t.status:
        if (t.status == LoginStatus.success) {
          _fb.login('guest');
        } else if (t.status == LoginStatus.failure) {
          _fb.loginFailed('guest');
        }
      case (EmailLoginState f, EmailLoginState t) when f.status != t.status:
        if (t.status == EmailLoginStatus.sent) _fb.emailOtpRequested();
      case (EmailOtpState f, EmailOtpState t) when f.status != t.status:
        if (t.status == EmailOtpStatus.success) {
          _fb.otpVerified();
          _fb.login('email');
        } else if (t.status == EmailOtpStatus.failure &&
            f.status == EmailOtpStatus.verifying) {
          _fb.loginFailed('email');
        }
      case (LogoutState f, LogoutState t) when f.status != t.status:
        if (t.status == LogoutStatus.success) _fb.logout();
      case (DeleteAccountState f, DeleteAccountState t)
          when f.status != t.status:
        if (t.status == DeleteAccountStatus.success) {
          _fb.accountDeletionCompleted();
        }
      case (EditProfileState f, EditProfileState t) when f.status != t.status:
        if (t.status == EditProfileStatus.success) _fb.profileUpdated();
      case (BlockPartnerState f, BlockPartnerState t)
          when f.status != t.status:
        if (t.status == BlockPartnerStatus.success) _fb.partnerBlocked();
      case (ReportPartnerState f, ReportPartnerState t)
          when f.status != t.status:
        if (t.status == ReportPartnerStatus.success) _fb.partnerReported();
      case (LocaleState f, LocaleState t) when f.language != t.language:
        _fb.languageChanged(t.language.name);
      case (ProfileDetailsState f, ProfileDetailsState t):
        if (f.status != t.status && t.status == ProfileDetailsStatus.loaded) {
          _fb.partnerDetailsViewed(t.profile.id);
        }
        favorite(f.toast, t.toast, 'profile_details');
      case (ChatDetailsState f, ChatDetailsState t):
        _chat(f, t);
      case (DiamondState f, DiamondState t):
        _diamonds(f, t);
      case (RealCallState f, RealCallState t):
        _call(f, t);
      default:
        break;
    }
  }

  /// Favorite added / removed (one toast = one event).
  void favorite(FavoriteToast? from, FavoriteToast? to, String source) {
    if (to == null || to.id == from?.id) return;
    switch (to.type) {
      case FavoriteToastType.added:
        _fb.favorite(added: true, source: source);
      case FavoriteToastType.removed:
        _fb.favorite(added: false, source: source);
      default:
        break;
    }
  }

  void _chat(ChatDetailsState f, ChatDetailsState t) {
    // A text message was acknowledged by the server.
    if (f.isSending && !t.isSending && t.sendError == null) {
      if (!f.messages.any((m) => m.fromMe)) _fb.chatStarted();
      _fb.messageSent();
    }
    if (f.isSendingImage && !t.isSendingImage && t.sendError == null) {
      _fb.imageMessageSent();
    }
  }

  void _diamonds(DiamondState f, DiamondState t) {
    final pack = f.packs.where((p) => p.id == t.selectedId).firstOrNull;
    // Checkout opened.
    if (f.purchasingId == null && t.purchasingId != null) {
      final p = t.packs.where((p) => p.id == t.purchasingId).firstOrNull;
      _fb.purchaseInitiated(
        packageId: p?.id,
        diamonds: p?.diamonds,
        price: p?.price,
      );
    }
    // One purchase notice = one outcome.
    final n = t.notice;
    if (n != null && n.id != f.notice?.id && !n.isPending) {
      final p =
          f.packs.where((p) => p.id == f.purchasingId).firstOrNull ?? pack;
      if (!n.isError) {
        _fb.purchaseCompleted(
          packageId: p?.id,
          diamonds: p?.diamonds,
          price: p?.price,
        );
      } else {
        _fb.purchaseFailed(
          cancelled: n.message == 'Payment cancelled',
          packageId: p?.id,
          price: p?.price,
        );
      }
    }
  }

  void _call(RealCallState f, RealCallState t) {
    final partnerId = (f.profile ?? t.profile)?.id;
    if (f.status != t.status && t.status == RealCallStatus.active) {
      _fb.callEvent(FbEvent.callConnected, partnerId: t.profile?.id);
    }
    // The call screen closed: it was on, now it is not.
    if (f.profile != null && t.profile == null) {
      final connected = f.status == RealCallStatus.active;
      if (connected) {
        _fb.callEvent(
          FbEvent.callEnded,
          partnerId: partnerId,
          callStatus: 'connected',
          durationSec: f.seconds,
        );
        _fb.callDuration(f.seconds, partnerId: partnerId);
      }
      if (t.endNotice != f.endNotice &&
          (t.endMessage == AppStrings.realCallFailed ||
              t.endMessage == AppStrings.realCallPermissionNeeded)) {
        _fb.callEvent(
          FbEvent.callFailed,
          partnerId: partnerId,
          callStatus: t.endMessage == AppStrings.realCallFailed
              ? 'failed'
              : 'permission_denied',
        );
      }
    }
  }
}
