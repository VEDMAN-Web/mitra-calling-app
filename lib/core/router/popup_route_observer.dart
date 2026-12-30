import 'package:flutter/widgets.dart';

/// Knows whether a dialog, bottom sheet or menu is open anywhere in the app
/// (buying diamonds, permissions, sending a gift...), so an automatic call
/// never rings over it.
class PopupRouteObserver extends NavigatorObserver {
  /// Route name for the "Buy Diamonds" sheet: opening the sheet alone does not
  /// pause automatic calls (only an active purchase process does).
  static const String diamondPurchaseRouteName = '/diamond-purchase';

  final Set<Route<dynamic>> _open = {};

  static final ValueNotifier<bool> isOpen = ValueNotifier(false);

  void _add(Route<dynamic>? route) {
    if (route is PopupRoute &&
        route.settings.name != diamondPurchaseRouteName) {
      _open.add(route);
    }
    _update();
  }

  void _remove(Route<dynamic>? route) {
    _open.remove(route);
    _update();
  }

  /// Routes can change while the tree is being built: tell listeners after.
  void _update() {
    if (_open.isNotEmpty == isOpen.value) return;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => isOpen.value = _open.isNotEmpty,
    );
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _remove(oldRoute);
    _add(newRoute);
  }
}
