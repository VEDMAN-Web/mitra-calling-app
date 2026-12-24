import '../../data/models/partner_profile.dart';
import '../../features/application_status/bloc/application_status_bloc.dart';
import '../../features/call/bloc/call_bloc.dart';
import '../../features/chat_details/bloc/chat_details_bloc.dart';
import '../../features/create_profile/bloc/create_profile_bloc.dart';
import '../../features/dashboard/bloc/dashboard_bloc.dart';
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
import '../router/app_router.dart';
import 'facebook_events.dart';

/// Translates Partner App BLoC intents (`onEvent`) and confirmed state
/// transitions (`onChange`) into Meta App Events via [FacebookEvents].
///
/// Called from `AnalyticsBlocObserver`, so feature BLoCs and UI widgets stay
/// completely decoupled. Every event emitted carries `app_type: "partner"`.
class FacebookBlocTracker {
  FacebookBlocTracker([FacebookEvents? events])
    : _fb = events ?? FacebookEvents.instance;

  final FacebookEvents _fb;
  bool _pendingAccountDeletion = false;

  // ---- user / system intents ----------------------------------------------

  void onEvent(Object? e) {
    switch (e) {
      case CreateProfileStarted():
        _fb.profileCreationStarted();
      case CallAcceptRequested():
        _fb.callAccepted(direction: 'incoming');
      case CallDeclineRequested():
        _fb.callRejected(direction: 'incoming');
      case CallEmojiSent():
        _fb.callEmojiSent(emojiId: e.emoji.id, direction: 'incoming');
      case OutgoingCallEmojiSent():
        _fb.callEmojiSent(emojiId: e.emoji.id, direction: 'outgoing');
      case ChatCallRequestAccepted():
        _fb.callRequestAccepted();
      case ChatCallRequestDeferred():
        _fb.callRequestDeferred();
      case WalletTabSelected():
        _fb.walletTabSelected(e.tab.name);
      case ProfileDeleteAccountRequested():
        _pendingAccountDeletion = true;
        _fb.accountDeletionInitiated();
      case ProfileLogoutRequested():
        _pendingAccountDeletion = false;
      case BlockedUserUnblocked():
        _fb.userUnblocked();
      default:
        break;
    }
  }

  // ---- confirmed state transitions ----------------------------------------

  void onChange(Object? from, Object? to) {
    switch ((from, to)) {
      case (LoginState f, LoginState t) when f.status != t.status:
        if (t.status == LoginStatus.success) {
          _fb.emailOtpRequested();
        } else if (t.status == LoginStatus.failure) {
          _fb.loginFailed('email_otp');
        }
      case (OtpState f, OtpState t) when f.status != t.status:
        if (t.status == OtpStatus.verified) {
          _fb.otpVerified();
          _fb.login('email_otp');
          if (t.nextRoute != null && t.nextRoute != AppRoutes.home) {
            _fb.registrationCompleted('email_otp');
          }
        } else if (t.status == OtpStatus.failure &&
            f.status == OtpStatus.verifying) {
          _fb.loginFailed('email_otp');
        }
      case (CreateProfileState f, CreateProfileState t)
          when f.status != t.status:
        if (t.status == CreateProfileStatus.saved) {
          if (t.isEditing) {
            _fb.profileUpdated();
          } else {
            _fb.profileCompleted();
          }
        }
      case (UploadIdState f, UploadIdState t) when f.status != t.status:
        if (t.status == UploadIdStatus.submitted) {
          _fb.idDocumentSubmitted(t.selected.name);
        }
      case (SelfieState f, SelfieState t) when f.status != t.status:
        if (t.status == SelfieStatus.submitted) {
          _fb.selfieVerificationSubmitted();
        } else if (t.status == SelfieStatus.failure) {
          _fb.selfieVerificationFailed();
        }
      case (ApplicationStatusState f, ApplicationStatusState t)
          when f.isLoading && !t.isLoading && t.error == null:
        if (t.status == VerificationStatus.approved) {
          _fb.partnerApproved();
        } else {
          _fb.applicationStatusChecked(t.status.name);
        }
      case (DashboardState f, DashboardState t):
        if (t.toggleCount != f.toggleCount) {
          _fb.onlineStatusChanged(isOnline: t.isOnline);
        } else if (t.actionErrorId != f.actionErrorId &&
            t.actionError != null) {
          _fb.onlineToggleFailed();
        }
      case (ChatDetailsState f, ChatDetailsState t):
        if (t.sentCount > f.sentCount) {
          if (!f.messages.items.any((m) => m.isMine)) {
            _fb.chatStarted();
          }
          if (f.isSendingImage) {
            _fb.imageMessageSent();
          } else {
            _fb.messageSent();
          }
        }
      case (CallState f, CallState t):
        _incomingCall(f, t);
      case (OutgoingCallState f, OutgoingCallState t):
        _outgoingCall(f, t);
      case (WalletState f, WalletState t):
        _wallet(f, t);
      case (PayoutAccountState f, PayoutAccountState t)
          when f.status != t.status:
        if (t.status == PayoutAccountStatus.saved) {
          _fb.payoutAccountSaved(t.input.method.name);
        } else if (t.status == PayoutAccountStatus.failure) {
          _fb.payoutAccountFailed(t.input.method.name);
        }
      case (ProfileState f, ProfileState t):
        if (!f.loggedOut && t.loggedOut) {
          if (_pendingAccountDeletion) {
            _pendingAccountDeletion = false;
            _fb.accountDeletionCompleted();
          } else {
            _fb.logout();
          }
        }
        if (t.uploadDone > f.uploadDone) {
          _fb.mediaUploaded(isReel: f.isUploadingReel);
        } else if (f.uploadError != t.uploadError && t.uploadError != null) {
          _fb.mediaUploadFailed(isReel: f.isUploadingReel);
        }
      case (UserSafetyState f, UserSafetyState t) when f.status != t.status:
        if (t.status == UserSafetyStatus.reported) {
          _fb.userReported();
        } else if (t.status == UserSafetyStatus.blocked) {
          _fb.userBlocked();
        }
      default:
        break;
    }
  }

  void _incomingCall(CallState from, CallState to) {
    if (from.phase == to.phase) return;
    const d = 'incoming';
    switch (to.phase) {
      case CallPhase.ringing:
        _fb.callEvent(
          FbEvent.incomingCallReceived,
          direction: d,
          targetUserId: to.call?.callerId,
        );
      case CallPhase.connecting:
        break;
      case CallPhase.active:
        _fb.callEvent(
          FbEvent.callConnected,
          direction: d,
          targetUserId: to.call?.callerId,
        );
      case CallPhase.idle:
        final callerId = from.call?.callerId;
        if (from.phase == CallPhase.ringing) {
          _fb.callEvent(
            FbEvent.callMissed,
            direction: d,
            targetUserId: callerId,
            callStatus: 'not_answered',
          );
        } else {
          _fb.callEvent(
            FbEvent.callEnded,
            direction: d,
            targetUserId: callerId,
            durationSec: from.elapsedSeconds,
            callStatus: 'completed',
          );
          _fb.callDuration(
            from.elapsedSeconds,
            direction: d,
            targetUserId: callerId,
          );
        }
    }
  }

  void _outgoingCall(OutgoingCallState from, OutgoingCallState to) {
    if (from.phase == to.phase) return;
    const d = 'outgoing';
    final userId = to.user.id;
    switch (to.phase) {
      case OutgoingCallPhase.starting:
        _fb.callEvent(
          FbEvent.outgoingCallInitiated,
          direction: d,
          targetUserId: userId,
        );
      case OutgoingCallPhase.active:
        _fb.callEvent(
          FbEvent.callConnected,
          direction: d,
          targetUserId: userId,
        );
      case OutgoingCallPhase.ended:
        if (to.unanswered) {
          _fb.callEvent(
            FbEvent.callRejected,
            direction: d,
            targetUserId: userId,
            callStatus: 'unanswered',
          );
        } else if (from.phase == OutgoingCallPhase.active) {
          _fb.callEvent(
            FbEvent.callEnded,
            direction: d,
            targetUserId: userId,
            durationSec: to.elapsedSeconds,
            callStatus: 'completed',
          );
          _fb.callDuration(
            to.elapsedSeconds,
            direction: d,
            targetUserId: userId,
          );
        } else {
          _fb.callEvent(
            FbEvent.callFailed,
            direction: d,
            targetUserId: userId,
            callStatus: 'failed',
          );
        }
      case OutgoingCallPhase.idle ||
          OutgoingCallPhase.ringing ||
          OutgoingCallPhase.connecting:
        break;
    }
  }

  void _wallet(WalletState from, WalletState to) {
    if (from.isWithdrawing &&
        !to.isWithdrawing &&
        to.noticeId != from.noticeId) {
      if (to.isError) {
        _fb.withdrawalFailed();
      } else {
        final paise = to.withdrawals.items.firstOrNull?.amountPaise ?? 0;
        _fb.withdrawalRequested(amountInr: paise / 100.0);
      }
    }
  }
}
