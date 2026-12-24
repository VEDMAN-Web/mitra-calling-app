import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/analytics/analytics_service.dart';
import 'package:mitra_partner_app/core/facebook/facebook_bloc_tracker.dart';
import 'package:mitra_partner_app/core/facebook/facebook_events.dart';
import 'package:mitra_partner_app/core/facebook/facebook_sdk_service.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/data/models/call_models.dart';
import 'package:mitra_partner_app/data/models/chat_models.dart';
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

class _CapturedCall {
  _CapturedCall(this.method, this.args);
  final String method;
  final Map<String, Object?> args;

  String? get eventName => (args['standard'] ?? args['name']) as String?;
  Map<String, Object?> get params =>
      (args['params'] as Map<Object?, Object?>?)?.cast<String, Object?>() ??
      const {};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<_CapturedCall> captured;

  setUp(() async {
    captured = [];
    FacebookSdkService.resetForTest();
    FacebookEvents.instance.resetForTest();
    FacebookEvents.instance.invokeOverride = (method, args) async {
      captured.add(_CapturedCall(method, args));
      return true;
    };
    await FacebookEvents.instance.onSdkReady(emitAppEvents: false);
  });

  tearDown(() {
    FacebookEvents.instance.resetForTest();
    FacebookSdkService.resetForTest();
  });

  test('every event forces app_type: "partner" and strips sensitive keys', () {
    final params = FacebookEvents.instance.buildParams({
      'app_type': 'user',
      'email': 'partner@example.com',
      'phone': '+919876543210',
      'otp': '123456',
      'upi_id': 'test@upi',
      'pan': 'ABCDE1234F',
      'method': 'email_otp',
      'is_online': true,
    });

    expect(params['app_type'], 'partner');
    expect(params['app_type'], isNot('user'));
    expect(params.containsKey('email'), isFalse);
    expect(params.containsKey('phone'), isFalse);
    expect(params.containsKey('otp'), isFalse);
    expect(params.containsKey('upi_id'), isFalse);
    expect(params.containsKey('pan'), isFalse);
    expect(params['method'], 'email_otp');
    expect(params['is_online'], 1);
  });

  test('parseCredentials accepts app_config JSON or direct Remote Config keys', () {
    final fromJson = FacebookSdkService.parseCredentials(
      appConfigJson:
          '{"facebook_app_id":"123456789012","facebook_client_token":"abcdef1234567890abcd"}',
    );
    expect(fromJson?.appId, '123456789012');
    expect(fromJson?.clientToken, 'abcdef1234567890abcd');

    final fromDirect = FacebookSdkService.parseCredentials(
      directAppId: '987654321098',
      directClientToken: 'token1234567890abcdef',
    );
    expect(fromDirect?.appId, '987654321098');
    expect(fromDirect?.clientToken, 'token1234567890abcdef');

    expect(
      FacebookSdkService.parseCredentials(
        directAppId: 'placeholder',
        directClientToken: 'placeholder',
      ),
      isNull,
    );
  });

  test('FacebookSdkService.init gracefully disables when Firebase missing', () async {
    final events = FacebookEvents.instance;
    events.resetForTest();
    events.log('before_init');
    await FacebookSdkService.init(isAndroidOverride: true, events: events);
    expect(events.isReady, isFalse);
  });

  test('queued events flush on SDK ready with MethodChannel', () async {
    final events = FacebookEvents.instance;
    events.resetForTest();
    final channelCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(FacebookEvents.channel, (call) async {
          channelCalls.add(call);
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(FacebookEvents.channel, null),
    );

    events.log('queued_partner_event', {'step': 'splash'});
    await events.onSdkReady(emitAppEvents: false);
    await pumpEventQueue();

    expect(channelCalls, isNotEmpty);
    final args = channelCalls.first.arguments as Map<Object?, Object?>;
    final params = args['params'] as Map<Object?, Object?>;
    expect(args['name'], 'queued_partner_event');
    expect(params['app_type'], 'partner');
    expect(channelCalls.first.method, 'logEvent');
  });

  test('AnalyticsService forwards button clicks and all Partner tabs/screens to Facebook', () async {
    final analytics = AnalyticsService.instance;
    analytics.logTabSelected('home');
    analytics.logTabSelected('users');
    analytics.logTabSelected('chats');
    analytics.logTabSelected('rewards');
    analytics.logTabSelected('me');
    analytics.logScreenView('outgoing_call');
    analytics.logScreenView('terms_conditions');
    analytics.logScreenView('privacy_policy');
    analytics.logScreenView('help_support');
    analytics.logScreenView('profile_settings');
    analytics.logButtonClick('Go Online');

    await pumpEventQueue();

    final names = captured.map((c) => c.eventName).toList();
    expect(
      names,
      containsAll([
        FbEvent.dashboardViewed,
        FbEvent.usersListViewed,
        FbEvent.chatsListViewed,
        FbEvent.giftRewardsViewed,
        FbEvent.profileViewed,
        FbEvent.outgoingCallViewed,
        FbEvent.termsOpened,
        FbEvent.privacyPolicyOpened,
        FbEvent.helpOpened,
        FbEvent.profileSettingsOpened,
        FbEvent.buttonClick,
      ]),
    );
    final click = captured.last;
    expect(click.eventName, FbEvent.buttonClick);
    expect(click.params['button_name'], 'go_online');
    for (final call in captured) {
      expect(call.params['app_type'], 'partner');
    }
  });

  test('tracks all Partner BLoC lifecycle, call, gift, and wallet events with app_type: "partner"', () async {
    final tracker = FacebookBlocTracker(FacebookEvents.instance);

    // 1. Auth & registration
    tracker.onChange(
      const LoginState(status: LoginStatus.submitting),
      const LoginState(status: LoginStatus.success),
    );
    tracker.onChange(
      const OtpState(status: OtpStatus.verifying),
      const OtpState(
        status: OtpStatus.verified,
        nextRoute: AppRoutes.becomePartner,
      ),
    );

    // 2. Profile completion & KYC
    tracker.onEvent(const CreateProfileStarted());
    tracker.onChange(
      const CreateProfileState(status: CreateProfileStatus.saving),
      const CreateProfileState(
        status: CreateProfileStatus.saved,
        isEditing: false,
      ),
    );
    tracker.onChange(
      const CreateProfileState(
        status: CreateProfileStatus.saving,
        isEditing: true,
      ),
      const CreateProfileState(
        status: CreateProfileStatus.saved,
        isEditing: true,
      ),
    );
    tracker.onChange(
      const UploadIdState(status: UploadIdStatus.editing),
      const UploadIdState(
        selected: IdDocumentType.aadhaar,
        status: UploadIdStatus.submitted,
      ),
    );
    tracker.onChange(
      const SelfieState(status: SelfieStatus.submitting),
      const SelfieState(status: SelfieStatus.submitted),
    );
    tracker.onChange(
      const ApplicationStatusState(isLoading: true),
      const ApplicationStatusState(
        isLoading: false,
        status: VerificationStatus.approved,
      ),
    );

    // 3. Online availability
    tracker.onChange(
      const DashboardState(isOnline: false, toggleCount: 0),
      const DashboardState(isOnline: true, toggleCount: 1),
    );

    // 4. Incoming & Outgoing calls
    final incoming = IncomingCall(
      callId: 'c1',
      channel: 'ch1',
      callerId: 'u1',
      callerName: 'User',
    );
    tracker.onChange(
      const CallState(phase: CallPhase.idle),
      CallState(phase: CallPhase.ringing, call: incoming),
    );
    tracker.onEvent(const CallAcceptRequested());
    tracker.onChange(
      CallState(phase: CallPhase.connecting, call: incoming),
      CallState(phase: CallPhase.active, call: incoming),
    );
    tracker.onChange(
      CallState(
        phase: CallPhase.active,
        call: incoming,
        elapsedSeconds: 120,
      ),
      const CallState(phase: CallPhase.idle),
    );
    tracker.onEvent(const CallDeclineRequested());

    const user = PartnerUser(id: 'u2', name: 'Rahul');
    tracker.onChange(
      const OutgoingCallState(user: user, phase: OutgoingCallPhase.idle),
      const OutgoingCallState(user: user, phase: OutgoingCallPhase.starting),
    );
    tracker.onChange(
      const OutgoingCallState(user: user, phase: OutgoingCallPhase.active),
      const OutgoingCallState(
        user: user,
        phase: OutgoingCallPhase.ended,
        elapsedSeconds: 45,
      ),
    );
    tracker.onEvent(
      const CallEmojiSent(CallEmojiItem(id: 'heart', emoji: '❤️', label: 'Love')),
    );

    // 5. Chat, Gifts, Wallet, Payouts, Safety, Logout/Delete
    tracker.onChange(
      const ChatDetailsState(isSending: true, sentCount: 0),
      ChatDetailsState(
        sentCount: 1,
        messages: PagedItems(
          items: [
            ChatMessage(
              id: 'm1',
              conversationId: 'conv1',
              text: 'hi',
              time: '10:00 AM',
              isMine: true,
              createdAt: DateTime(2026),
            ),
          ],
        ),
      ),
    );
    FacebookEvents.instance.giftReceived(
      giftId: 'rose',
      diamonds: 10,
      bonusInr: 5,
    );
    tracker.onChange(
      const PayoutAccountState(
        input: PayoutAccountInput(method: PayoutMethod.upi),
        status: PayoutAccountStatus.saving,
      ),
      const PayoutAccountState(
        input: PayoutAccountInput(method: PayoutMethod.upi),
        status: PayoutAccountStatus.saved,
      ),
    );
    tracker.onEvent(const WalletTabSelected(WalletTab.withdrawals));
    tracker.onChange(
      const WalletState(isWithdrawing: true, noticeId: 0),
      WalletState(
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
    );
    tracker.onChange(
      const UserSafetyState(status: UserSafetyStatus.submitting),
      const UserSafetyState(status: UserSafetyStatus.blocked),
    );
    tracker.onChange(
      const UserSafetyState(status: UserSafetyStatus.submitting),
      const UserSafetyState(status: UserSafetyStatus.reported),
    );
    tracker.onEvent(const BlockedUserUnblocked('u2'));
    tracker.onEvent(const ProfileDeleteAccountRequested());
    tracker.onChange(
      const ProfileState(loggedOut: false),
      const ProfileState(loggedOut: true),
    );
    tracker.onEvent(const ProfileLogoutRequested());
    tracker.onChange(
      const ProfileState(loggedOut: false),
      const ProfileState(loggedOut: true),
    );

    await pumpEventQueue();

    final names = captured.map((c) => c.eventName).toList();
    expect(
      names,
      containsAll([
        FbEvent.emailOtpRequested,
        FbEvent.otpVerified,
        FbEvent.loginSuccess,
        'completed_registration',
        FbEvent.profileCreationStarted,
        FbEvent.profileCompleted,
        FbEvent.profileUpdated,
        FbEvent.idDocumentSubmitted,
        FbEvent.selfieVerificationSubmitted,
        FbEvent.partnerApproved,
        FbEvent.onlineStatusChanged,
        FbEvent.wentOnline,
        FbEvent.incomingCallReceived,
        FbEvent.callAccepted,
        FbEvent.callConnected,
        FbEvent.callEnded,
        FbEvent.callDuration,
        FbEvent.callRejected,
        FbEvent.outgoingCallInitiated,
        FbEvent.callEmojiSent,
        FbEvent.chatStarted,
        FbEvent.messageSent,
        FbEvent.giftReceived,
        FbEvent.payoutAccountSaved,
        FbEvent.walletTabSelected,
        FbEvent.withdrawalRequested,
        FbEvent.userBlocked,
        FbEvent.userReported,
        FbEvent.userUnblocked,
        FbEvent.accountDeletionInitiated,
        FbEvent.accountDeletionCompleted,
        FbEvent.logout,
      ]),
    );

    for (final call in captured) {
      expect(
        call.params['app_type'],
        'partner',
        reason: 'Event ${call.eventName} must send app_type: "partner"',
      );
      expect(call.params['app_type'], isNot('user'));
    }
  });
}
