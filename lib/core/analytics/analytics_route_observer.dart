import 'package:flutter/material.dart';

import 'analytics_service.dart';

/// Logs a `screen_view` whenever a named page becomes the visible route.
/// Dialogs, sheets and pickers (popup routes) are ignored.
class AnalyticsRouteObserver extends NavigatorObserver {
  AnalyticsRouteObserver([AnalyticsService? service])
    : _analytics = service ?? AnalyticsService.instance;

  final AnalyticsService _analytics;

  static String? _nameOf(Route<dynamic>? route) {
    if (route is! PageRoute) return null;
    final name = route.settings.name;
    if (name == null || name.isEmpty) return null;
    if (name == '/') return 'splash';
    return AnalyticsService.slug(name);
  }

  void _log(Route<dynamic>? route) {
    final name = _nameOf(route);
    if (name != null) _analytics.logScreenView(name);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _log(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(previousRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(previousRoute);
}
