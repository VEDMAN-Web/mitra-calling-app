import 'package:flutter/material.dart';

import '../../data/models/chat_models.dart';
import '../../data/models/id_document_type.dart';
import '../../data/models/partner_profile.dart';
import '../../data/models/wallet_models.dart';
import '../../features/application_status/view/application_status_screen.dart';
import '../../features/become_partner/view/become_partner_screen.dart';
import '../../features/chat_details/view/chat_details_screen.dart';
import '../../features/create_profile/view/create_profile_screen.dart';
import '../../features/home/view/home_screen.dart';
import '../../features/identity_verification/view/identity_verification_screen.dart';
import '../../features/incoming_call/view/incoming_call_screen.dart';
import '../../features/login/view/login_screen.dart';
import '../../features/otp/view/otp_screen.dart';
import '../../features/payout_account/view/payout_account_screen.dart';
import '../../features/payout_summary/view/payout_summary_screen.dart';
import '../../features/selfie_verification/view/selfie_verification_screen.dart';
import '../../features/splash/view/splash_screen.dart';
import '../../features/upload_id/view/upload_id_screen.dart';
import '../../features/video_call/view/video_call_screen.dart';
import '../../features/wallet/view/wallet_screen.dart';

class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String otp = '/otp';
  static const String becomePartner = '/become-partner';
  static const String createProfile = '/create-profile';
  static const String identityVerification = '/identity-verification';
  static const String uploadId = '/upload-id';
  static const String selfieVerification = '/selfie-verification';
  static const String applicationStatus = '/application-status';
  static const String home = '/home';
  static const String chatDetails = '/chat-details';
  static const String incomingCall = '/incoming-call';
  static const String videoCall = '/video-call';
  static const String payoutSummary = '/payout-summary';
  static const String wallet = '/wallet';
  static const String payoutAccount = '/payout-account';

  /// Where a signed-in partner lands, based on their verification status.
  static String forPartner(PartnerProfile partner) =>
      switch (partner.verificationStatus) {
        VerificationStatus.approved => home,
        VerificationStatus.inReview => applicationStatus,
        VerificationStatus.notSubmitted ||
        VerificationStatus.rejected => becomePartner,
      };
}

/// Arguments for the selfie step: the ID chosen on the previous screen.
class SelfieArgs {
  const SelfieArgs({required this.idType, required this.idImagePath});

  final IdDocumentType idType;
  final String idImagePath;
}

class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.login:
        return _route(settings, const LoginScreen());
      case AppRoutes.otp:
        return _route(
          settings,
          OtpScreen(phone: settings.arguments! as String),
        );
      case AppRoutes.becomePartner:
        return _route(settings, const BecomePartnerScreen());
      case AppRoutes.createProfile:
        // `true` opens it as "Edit profile" (pops after saving).
        return _route(
          settings,
          CreateProfileScreen(isEditing: settings.arguments as bool? ?? false),
        );
      case AppRoutes.identityVerification:
        return _route(settings, const IdentityVerificationScreen());
      case AppRoutes.uploadId:
        return _route(settings, const UploadIdScreen());
      case AppRoutes.selfieVerification:
        return _route(
          settings,
          SelfieVerificationScreen(args: settings.arguments as SelfieArgs?),
        );
      case AppRoutes.applicationStatus:
        return _route(settings, const ApplicationStatusScreen());
      case AppRoutes.home:
        // Optional bottom-tab index to open on.
        return _route(
          settings,
          HomeScreen(initialTab: settings.arguments as int? ?? 0),
        );
      case AppRoutes.chatDetails:
        return _route(
          settings,
          ChatDetailsScreen(chat: settings.arguments! as ChatPreview),
        );
      case AppRoutes.incomingCall:
        return _route(
          settings,
          IncomingCallScreen(callerName: settings.arguments! as String),
        );
      case AppRoutes.videoCall:
        return _route(
          settings,
          VideoCallScreen(callerName: settings.arguments! as String),
        );
      case AppRoutes.payoutSummary:
        return _route(settings, const PayoutSummaryScreen());
      case AppRoutes.wallet:
        return _route(settings, const WalletScreen());
      case AppRoutes.payoutAccount:
        return _route(
          settings,
          PayoutAccountScreen(current: settings.arguments as PayoutAccount?),
        );
      default:
        return _route(settings, const SplashScreen());
    }
  }

  static MaterialPageRoute<void> _route(RouteSettings settings, Widget page) =>
      MaterialPageRoute<void>(builder: (_) => page, settings: settings);
}
