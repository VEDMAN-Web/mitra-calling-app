import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/analytics/analytics_bloc_observer.dart';
import 'package:mitra_partner_app/core/analytics/analytics_route_observer.dart';
import 'package:mitra_partner_app/core/analytics/analytics_service.dart';
import 'package:mitra_partner_app/core/facebook/facebook_bloc_tracker.dart';
import 'package:mitra_partner_app/core/facebook/facebook_events.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/data/models/call_models.dart';
import 'package:mitra_partner_app/data/models/id_document_type.dart';
import 'package:mitra_partner_app/data/models/paginated_list.dart';
import 'package:mitra_partner_app/data/models/partner_profile.dart';
import 'package:mitra_partner_app/data/models/partner_user.dart';
import 'package:mitra_partner_app/data/models/wallet_models.dart';
import 'package:mitra_partner_app/features/application_status/bloc/application_status_bloc.dart';
import 'package:mitra_partner_app/features/call/bloc/call_bloc.dart';
import 'package:mitra_partner_app/features/chat_details/bloc/chat_details_bloc.dart';
import 'package:mitra_partner_app/features/create_profile/bloc/create_profile_bloc.dart';
import 'package:mitra_partner_app/features/dashboard/bloc/dashboard_bloc.dart';
import 'package:mitra_partner_app/features/login/bloc/login_bloc.dart';
import 'package:mitra_partner_app/features/otp/bloc/otp_bloc.dart';
import 'package:mitra_partner_app/features/outgoing_call/bloc/outgoing_call_bloc.dart';
import 'package:mitra_partner_app/features/payout_account/bloc/payout_account_bloc.dart';
import 'package:mitra_partner_app/features/profile/bloc/profile_bloc.dart';
import 'package:mitra_partner_app/features/safety/bloc/blocked_users_bloc.dart';
import 'package:mitra_partner_app/features/safety/bloc/user_safety_bloc.dart';
import 'package:mitra_partner_app/features/selfie_verification/bloc/selfie_bloc.dart';
import 'package:mitra_partner_app/features/upload_id/bloc/upload_id_bloc.dart';
import 'package:mitra_partner_app/features/wallet/bloc/wallet_bloc.dart';

class _DummyBloc extends Bloc<Object, int> {
  _DummyBloc() : super(0);
}

void main() {
  test('slug makes stable snake_case names', () {
    expect(AnalyticsService.slug('Start registration →'), 'start_registration');
    expect(AnalyticsService.slug('/chat-details'), 'chat_details');
    expect(AnalyticsService.slug('ChatMessageSent'), 'chat_message_sent');
    expect(AnalyticsService.slug('→'), 'unknown');
  });

  test('sanitize drops sensitive keys and caps values', () {
    final out = AnalyticsService.sanitize({
      'phone_number': '123',
      'otp': '1111',
      'email': 'a@b.c',
      'upi_id': 'test@upi',
      'pan': 'ABCDE1234F',
      'account_number': '1234567890',
      'ifsc': 'HDFC0001234',
      'message_text': 'hi',
      'button_name': 'verify',
      'ok': 'x' * 300,
      'flag': true,
      'none': null,
    });
    expect(out.keys.toSet(), {'button_name', 'ok', 'flag'});
    expect((out['ok']! as String).length, 100);
    expect(out['flag'], 1);
  });

  test('disabled service never throws', () {
    final a = AnalyticsService.instance;
    expect(a.isEnabled, isFalse);
    a.logEvent('x');
    a.logButtonClick('y');
    a.logScreenView('home');
    expect(a.currentScreen, 'home');
  });

  test('route observer tracks named page routes only', () {
    final observer = AnalyticsRouteObserver();
    final page = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/otp'),
      builder: (_) => const SizedBox(),
    );
    observer.didPush(page, null);
    expect(AnalyticsService.instance.currentScreen, 'otp');
    observer.didPush(
      _Popup(const RouteSettings(name: 'dlg')),
      page,
    );
    expect(AnalyticsService.instance.currentScreen, 'otp');
  });

  test('Firebase Analytics observer emits all Partner App business events', () {
    final emitted = <(String, Map<String, Object>)>[];
    final service = AnalyticsService.instance;
    service.eventObserver = (name, params) => emitted.add((name, params));
    addTearDown(() => service.eventObserver = null);

    FacebookEvents.instance.onSdkUnavailable();
    addTearDown(FacebookEvents.instance.resetForTest);

    final observer = AnalyticsBlocObserver(
      service,
      FacebookBlocTracker(FacebookEvents.instance),
    );
    final bloc = _DummyBloc();
    addTearDown(bloc.close);

    // Auth & registration
    observer.onChange(
      bloc,
      const Change(
        currentState: LoginState(status: LoginStatus.submitting),
        nextState: LoginState(status: LoginStatus.success),
      ),
    );
    observer.onChange(
      bloc,
      const Change(
        currentState: OtpState(status: OtpStatus.verifying),
        nextState: OtpState(
          status: OtpStatus.verified,
          nextRoute: AppRoutes.becomePartner,
        ),
      ),
    );

    // Profile & KYC
    observer.onEvent(bloc, const CreateProfileStarted());
    observer.onChange(
      bloc,
      const Change(
        currentState: CreateProfileState(status: CreateProfileStatus.saving),
        nextState: CreateProfileState(
          status: CreateProfileStatus.saved,
          isEditing: false,
        ),
      ),
    );
    observer.onChange(
      bloc,
      const Change(
        currentState: UploadIdState(status: UploadIdStatus.editing),
        nextState: UploadIdState(
          selected: IdDocumentType.aadhaar,
          status: UploadIdStatus.submitted,
        ),
      ),
    );
    observer.onChange(
      bloc,
      const Change(
        currentState: SelfieState(status: SelfieStatus.submitting),
        nextState: SelfieState(status: SelfieStatus.submitted),
      ),
    );
    observer.onChange(
      bloc,
      const Change(
        currentState: ApplicationStatusState(isLoading: true),
        nextState: ApplicationStatusState(
          isLoading: false,
          status: VerificationStatus.approved,
        ),
      ),
    );

    // Online status
    observer.onChange(
      bloc,
      const Change(
        currentState: DashboardState(isOnline: false, toggleCount: 0),
        nextState: DashboardState(isOnline: true, toggleCount: 1),
      ),
    );

    // Calls & Emoji
    final incoming = IncomingCall(
      callId: 'c1',
      channel: 'ch1',
      callerId: 'u1',
      callerName: 'User',
    );
    observer.onChange(
      bloc,
      Change(
        currentState: const CallState(phase: CallPhase.idle),
        nextState: CallState(phase: CallPhase.ringing, call: incoming),
      ),
    );
    observer.onEvent(bloc, const CallAcceptRequested());
    observer.onChange(
      bloc,
      Change(
        currentState: CallState(phase: CallPhase.active, call: incoming),
        nextState: const CallState(phase: CallPhase.idle),
      ),
    );
    observer.onEvent(
      bloc,
      const CallEmojiSent(CallEmojiItem(id: 'heart', emoji: '❤️', label: 'Love')),
    );
    const user = PartnerUser(id: 'u2', name: 'Rahul');
    observer.onChange(
      bloc,
      const Change(
        currentState: OutgoingCallState(user: user, phase: OutgoingCallPhase.idle),
        nextState: OutgoingCallState(user: user, phase: OutgoingCallPhase.starting),
      ),
    );
    observer.onChange(
      bloc,
      const Change(
        currentState: OutgoingCallState(user: user, phase: OutgoingCallPhase.active),
        nextState: OutgoingCallState(
          user: user,
          phase: OutgoingCallPhase.ended,
          elapsedSeconds: 30,
        ),
      ),
    );

    // Chat, Gift, Wallet, Payouts, Safety, Account Deletion
    observer.onChange(
      bloc,
      const Change(
        currentState: ChatDetailsState(isSendingImage: true, sentCount: 0),
        nextState: ChatDetailsState(sentCount: 1),
      ),
    );
    service.logGiftReceived(giftId: 'rose', diamonds: 10, bonusInr: 5);
    observer.onChange(
      bloc,
      const Change(
        currentState: PayoutAccountState(
          input: PayoutAccountInput(method: PayoutMethod.upi),
          status: PayoutAccountStatus.saving,
        ),
        nextState: PayoutAccountState(
          input: PayoutAccountInput(method: PayoutMethod.upi),
          status: PayoutAccountStatus.saved,
        ),
      ),
    );
    observer.onEvent(bloc, const WalletTabSelected(WalletTab.withdrawals));
    observer.onChange(
      bloc,
      Change(
        currentState: const WalletState(isWithdrawing: true, noticeId: 0),
        nextState: WalletState(
          isWithdrawing: false,
          noticeId: 1,
          isError: false,
          withdrawals: PagedItems(
            items: [
              WithdrawalRequest(
                id: 'w1',
                amountPaise: 50000,
                status: 'requested',
                requestedAt: DateTime(2026),
              ),
            ],
          ),
        ),
      ),
    );
    observer.onChange(
      bloc,
      const Change(
        currentState: UserSafetyState(status: UserSafetyStatus.submitting),
        nextState: UserSafetyState(status: UserSafetyStatus.blocked),
      ),
    );
    observer.onChange(
      bloc,
      const Change(
        currentState: UserSafetyState(status: UserSafetyStatus.submitting),
        nextState: UserSafetyState(status: UserSafetyStatus.reported),
      ),
    );
    observer.onEvent(bloc, const BlockedUserUnblocked('u2'));
    observer.onEvent(bloc, const ProfileDeleteAccountRequested());
    observer.onChange(
      bloc,
      const Change(
        currentState: ProfileState(loggedOut: false),
        nextState: ProfileState(loggedOut: true),
      ),
    );

    final names = emitted.map((e) => e.$1).toList();
    expect(
      names,
      containsAll([
        AnalyticsEvents.loginOtpRequested,
        AnalyticsEvents.otpVerified,
        AnalyticsEvents.login,
        AnalyticsEvents.signUp,
        AnalyticsEvents.profileCreationStarted,
        AnalyticsEvents.profileCompleted,
        AnalyticsEvents.idDocumentSubmitted,
        AnalyticsEvents.selfieVerificationSubmitted,
        AnalyticsEvents.partnerApproved,
        AnalyticsEvents.availabilityToggled,
        AnalyticsEvents.callReceived,
        AnalyticsEvents.callAccepted,
        AnalyticsEvents.callEnded,
        AnalyticsEvents.callEmojiSent,
        AnalyticsEvents.callStarted,
        AnalyticsEvents.chatStarted,
        AnalyticsEvents.chatMessageSent,
        AnalyticsEvents.giftReceived,
        AnalyticsEvents.payoutAccountSaved,
        AnalyticsEvents.walletTabSelected,
        AnalyticsEvents.withdrawalRequested,
        AnalyticsEvents.userBlocked,
        AnalyticsEvents.userReported,
        AnalyticsEvents.userUnblocked,
        AnalyticsEvents.accountDeletionInitiated,
        AnalyticsEvents.accountDeletionCompleted,
      ]),
    );

    for (final item in emitted) {
      expect(item.$2['app_type'], 'partner');
      expect(item.$2['user_type'], 'partner');
    }
  });
}

class _Popup extends PopupRoute<void> {
  _Popup(RouteSettings settings) : super(settings: settings);
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => null;
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Widget buildPage(BuildContext c, Animation<double> a, Animation<double> s) =>
      const SizedBox();
}
