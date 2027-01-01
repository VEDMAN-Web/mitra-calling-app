import 'package:flutter/material.dart';

import '../../features/home/view/home_screen.dart';
import '../../data/models/chat_preview.dart';
import '../../data/models/guest_user_model.dart';
import '../../features/blocked_partners/view/blocked_partners_screen.dart';
import '../../features/chat_details/view/chat_details_screen.dart';
import '../../data/models/profile_model.dart';
import '../../features/edit_profile/view/edit_profile_screen.dart';
import '../../features/email_login/view/email_login_screen.dart';
import '../../features/email_otp/view/email_otp_screen.dart';
import '../../features/favorites/view/favorites_screen.dart';
import '../../features/login/view/login_screen.dart';
import '../../features/profile_details/view/profile_details_screen.dart';
import '../../features/splash/view/splash_screen.dart';
import '../../features/wallet/view/wallet_history_screen.dart';
import '../../features/web_view/view/web_view_screen.dart';

class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String emailLogin = '/email-login';
  static const String emailOtp = '/email-otp';
  static const String home = '/home';
  static const String profileDetails = '/profile-details';
  static const String editProfile = '/edit-profile';
  static const String favorites = '/favorites';
  static const String walletHistory = '/wallet-history';
  static const String blockedPartners = '/blocked-partners';
  static const String chatDetails = '/chat-details';
  static const String webView = '/web-view';
}

class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.login:
        return _route<void>(settings, const LoginScreen());
      case AppRoutes.emailLogin:
        // Argument: whether the terms were already agreed on Login.
        return _route<void>(
          settings,
          EmailLoginScreen(agreed: settings.arguments as bool? ?? false),
        );
      case AppRoutes.emailOtp:
        return _route<void>(
          settings,
          EmailOtpScreen(args: settings.arguments! as EmailOtpArgs),
        );
      case AppRoutes.home:
        return _route<void>(settings, const HomeScreen());
      case AppRoutes.profileDetails:
        // Pops with the profile so Discover can sync its favorite heart.
        return _route<ProfileModel>(
          settings,
          ProfileDetailsScreen(profile: settings.arguments! as ProfileModel),
        );
      case AppRoutes.editProfile:
        // Pops with the updated user after a successful save.
        return _route<GuestUserModel>(
          settings,
          EditProfileScreen(user: settings.arguments! as GuestUserModel),
        );
      case AppRoutes.favorites:
        // Pops with {profileId: isFavorited} for every heart changed inside,
        // so the Discover grid can stay in sync.
        return _route<Map<String, bool>>(settings, const FavoritesScreen());
      case AppRoutes.walletHistory:
        return _route<void>(settings, const WalletHistoryScreen());
      case AppRoutes.blockedPartners:
        return _route<void>(settings, const BlockedPartnersScreen());
      case AppRoutes.chatDetails:
        return _route<void>(
          settings,
          ChatDetailsScreen(chat: settings.arguments! as ChatPreview),
        );
      case AppRoutes.webView:
        return _route<void>(
          settings,
          WebViewScreen(args: settings.arguments! as WebViewArgs),
        );
      default:
        return _route<void>(settings, const SplashScreen());
    }
  }

  static MaterialPageRoute<T> _route<T>(RouteSettings settings, Widget page) =>
      MaterialPageRoute<T>(builder: (_) => page, settings: settings);
}
