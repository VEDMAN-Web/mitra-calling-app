import 'package:flutter/widgets.dart';

import 'analytics_service.dart';

/// Logs a `screen_view` for every page route that is pushed, popped back to,
/// or replaced. Dialogs and bottom sheets (PopupRoutes) are ignored.
class AnalyticsRouteObserver extends NavigatorObserver {
  AnalyticsRouteObserver([AnalyticsService? service])
    : _analytics = service ?? AnalyticsService.instance;

  final AnalyticsService _analytics;

  static const _names = {
    '/': 'splash',
    '/login': 'login',
    '/email-login': 'email_login',
    '/email-otp': 'email_otp',
    '/home': 'home',
    '/profile-details': 'profile_details',
    '/edit-profile': 'edit_profile',
    '/favorites': 'favorites',
    '/chat-details': 'chat_details',
    '/web-view': 'web_view',
    '/real-call': 'real_call',
    '/video-call': 'video_call',
    '/incoming-recorded-call': 'incoming_recorded_call',
  };

  void _track(Route<dynamic>? route) {
    if (route is! PageRoute) return;
    final raw = route.settings.name;
    if (raw == null) return;
    final name = _names[raw] ?? raw.replaceAll('/', '_');
    // Home reports its own tab as the screen (see HomeBloc handling).
    _analytics.logScreenView(name == 'home' ? _analytics.homeScreen : name);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _track(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _track(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _track(previousRoute);
}
